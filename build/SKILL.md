---
name: build
description: Stage 4 of the app pipeline — implement exactly one ticket from plan/tickets/ (pass the ID, e.g. T04). The implementer routing.md picks writes the code after an approach discussion when the ticket is hard, a verifier exercises acceptance, /multi-review reviews in rounds and commits. Visual screenshot step runs when the project declares a design spec. /run-track calls this per ticket.
disable-model-invocation: true
---

Implement one ticket, exactly. "The orchestrator" below is whoever runs this skill — this thread, or under /run-track a per-ticket sub-orchestrator — and every rule applies to it unchanged. Argument: a ticket ID like `T04`. If none is given, read `plan/tickets/`, propose the lowest-numbered open ticket whose dependencies are all done, and confirm with the user before starting.

Read first, every run:
- `~/.claude/skills/_pipeline/workers.md` — roles, models, how to dispatch (`delegate_task`), fallback.
- `~/.claude/skills/_pipeline/report-format.md` — the block every worker ends with.
- `~/.claude/skills/_pipeline/ticket-format.md` — the definition of "done".
- `~/.claude/skills/_pipeline/routing.md` — which implementer role and effort this ticket gets, and whether the approach is discussed first.
- `~/.claude/skills/_pipeline/mailbox.md` — the progress and inbox files every worker keeps; its obligations go into every worker prompt.
- `plan/STANDARDS.md` in the repo — the coding standards every worker reads; its S items go into the review brief.

## Division of labor

- **The implementer writes the code.** The orchestrator never implements a ticket itself. Exception: only if the user explicitly says so for that ticket.
- **The verifier exercises acceptance** by running the app. Reading code does not count.
- **/multi-review is the single review layer:** four agent reviewers plus CodeRabbit, rounds until they are satisfied (the fixer fixes or disagrees with evidence), build+test gate, commit. Build does NOT run its own auditors first — that used to review the same diff twice and doubled the cost.
- **The orchestrator routes and judges.** It writes the brief, reads the workers' compact reports, spot-reads only the lines a disputed finding cites, and makes every decision.

## Reading discipline — size-gated

After the implementer finishes, run `git diff --stat` (never a bare `git diff` by reflex).

- **Small diff (under ~200 changed lines):** The orchestrator may read the full diff ONCE, before writing the brief. That is cheaper and faster than writing blind and dispatching workers to describe it.
- **Large diff (over ~200 lines):** The orchestrator never reads the whole diff. Inputs are the stat, the implementer's summary, and worker reports. Open a file only to settle a specific finding, and only the cited region (±30 lines).

Either way, the line-by-line review is done by the workers in /multi-review, never by the orchestrator.

## Step 0 — orient

1. Read `plan/INDEX.md` (missing → tell the user to run /plan first and stop).
2. Read the ticket file. If its Status is not `open`, or any ticket it depends on is not `done`, stop and say so.
3. Read the ticket's milestone entry in `plan/02-milestones.md`; skim `plan/CORRECTIONS.md` if it exists — a correction may affect this ticket.
3b. **Drift check — before spending an implementer run.** Run `~/.claude/skills/_pipeline/ticket-drift.sh <ID>` and read its output, not the tree. It derives the ticket's base commit (the last `plan:` commit that touched the file), classifies every backticked cite as `ok` / `touched since base` / `MISSING`, and checks that each `Depends on` ticket's done-commit is an ancestor of HEAD. Then decide:
   - a `MISSING` cite the ticket treats as already existing → the ticket is stale. STOP, list them, and hand the user the choice: quick inline fix of the cite if the intent is unambiguous, or `/plan amend`. A `MISSING` cite the ticket is about to create is fine.
   - a `touched` file → the ticket's description of it may be wrong. Open only that file's cited region and confirm the "today the code does X" sentences before dispatching.
   - a dependency `NOT in this tree` → you are on the wrong branch. STOP.
   This costs one command and would have caught T11, RB05 and CH10 before Codex ran. If the ticket is a stub (no Build section), stop and say it needs `/plan amend` to be filled in.
4. Run `git status`. Unrelated uncommitted work → commit it separately (or report it) BEFORE the implementer starts, so the ticket's diff stays auditable. **One build per checkout.** If another /build is in progress here (an `in progress` ticket that is not this one, or a live implementer subthread) and this thread is not already in its own worktree (`git rev-parse --git-dir` and `git rev-parse --git-common-dir` print the same path in the main checkout and different paths in a worktree), STOP and tell the user to start this /build again as a T3 worktree thread based on the working branch. A plain `git worktree add` mid-build does not help: a delegated child copies its parent thread's worktree when it is created (`makeSubagentChildThread` in the app's `SubagentProjection.ts`), so only moving the thread itself (`t3_worktree_handoff`, as /run-track does before its first spawn) puts workers in a new folder. Two implementers in one checkout commit each other's edits (CH2 ∥ V07, 2026-09-14).
5. Set the ticket's Status to `in progress`. Note the wall-clock start time for the ledger.

## Step 1 — implement

Route first with `_pipeline/routing.md`: the tier (S, M, L or UI) decides the implementer role (implementer-sol, implementer-astra or implementer-ui), its effort, and whether the approach is discussed first. Say which tier, role and effort were chosen and why.

**Step 1a — approach discussion (when routing.md says so).** Spawn the **planner** role with routing.md's planner prompt, judge its report as routing.md describes (fences, the simpler option, ticket-vs-code gaps settled inline with the user when they change what the ticket builds), write the approved steps to `.scratch/orchestrate/<ID>/plan.md`, and quote them in the implementer prompt. One round; a second only if the plan is wrong.

**Step 1b — implement.** Create `.scratch/orchestrate/<ID>/` with an empty `inbox.md` (mailbox.md), spawn the implementer, arm the Monitor on its `progress.md`, and intervene through `inbox.md` by mailbox.md's rules. Tell the user the child is visible in the sidebar. Prompt (followed by the mailbox obligations and the stop rule, per workers.md):

> Implement ticket \<ID\> exactly as written in plan/tickets/\<file\>. First read plan/INDEX.md, AGENTS.md and plan/STANDARDS.md and follow the plan discipline and the standards: the smallest change that meets acceptance, reuse before adding, no single-use abstractions. \<When a plan was approved: "Approved plan, deviate only by stopping and reporting:" + the steps.\> Build only what the ticket's Build section says. 'Not in this ticket' is a hard fence. 'Test budget' is exact — write the new tests it names and no others; update existing tests only where the budget names them; never delete or weaken a test to get green. No drive-by refactors; match the codebase's existing style. If the ticket cannot be done as written, or its Escape hatch condition is met — wrong assumption, missing dependency, contradiction with the shipped code — STOP before writing a workaround and report: (1) exactly what is wrong, quoting the ticket line and the code that contradicts it, (2) the smallest change outside the ticket that would unblock it — which files, roughly how many lines, and whether it crosses a fence. Do not make that change; wait for the orchestrator. When done, summarize: what you changed, which entry points you touched, which tests you added, and anything you noticed but deliberately left alone.

- Confirm from the spawn echo which model and effort actually ran; say so in the final report.
- Implementer fails entirely → STOP. Never implement in Claude instead.
- Implementer reports the ticket can't be done as written → this is a **decision for the user, made inline**, not automatically a blocked ticket. The orchestrator first checks the implementer's claim against the code (open only the cited region). Then ask the user ONE plain-English yes/no question with AskUserQuestion: what the ticket said, what the code actually does, the exact proposed deviation (files, rough line count, which fence it crosses), and a recommendation.
  - **User says yes** → append a row to `plan/CORRECTIONS.md` (date · ticket · plan said · reality · decision: approved inline, what was allowed), add the extra files/tests to the review brief's G-checklist so /multi-review holds the implementer to exactly the approved scope, re-dispatch the implementer with the approval quoted verbatim, and continue. One approval per ticket; a second stop on the same ticket means the ticket is wrong, not the code — block it.
  - **User says no, or the deviation changes what the ticket builds, touches a D-record, a milestone gate, a contract, or another ticket's ownership** → set Status `blocked (<reason>)`, relay the implementer's reasoning verbatim, and STOP. That is `/plan amend` territory.
  - The line between the two: an inline approval changes *how* the ticket meets its acceptance; anything that changes *what* the acceptance is goes to amend. RB03's typecheck repairs and RB04's desktop state root were inline-sized; D14 (mode lock) was not.

## Step 2 — verify acceptance, and write the brief in parallel

Spawn ONE **verifier** (single, because it runs the app — two would fight over the dev server and database). Prompt:

> Read the ticket at \<path\>. For each Acceptance item, actually exercise it — run the app or command and observe behavior; reading code does not count. Items marked (device) are NOT exercised: report them as `→ M<n> gate`. Report one line per item: `<item> → verified (what you observed)` or `→ NOT verified (why)`. Never claim verified for anything you didn't exercise. End with the standard VERDICT/FINDINGS block.

While the verifier runs, the orchestrator writes the review brief (Step 3) — it does not depend on the verifier's result.

## Step 3 — write the review brief

Write it to `.scratch/orchestrate/<ID>/brief.md`. Inputs: the ticket, `git diff --stat`, and — only under the small-diff gate — the diff itself. The implementer's summary is for the orchestrator only: use it to decide *what to check* (a file it mentions → a G item), never paste what it *claims* — no test counts, no "N/N pass", no "verified", no corrective-run narrative. A reviewer told what the author says happened tends to confirm it (brief-RN01, 2026-09-13, did exactly this). Same rule for anything the orchestrator noticed while reading the diff: it becomes a neutral question ("is the empty-list case in X handled?"), never a claim ("X mishandles the empty list"). Sections:

1. **Goal-adherence checklist, G1…** — mechanical, derived from the ticket: each Build bullet ("was this built?"); each "Not in this ticket" fence ("was this touched? touching it = blocker"); the exact test budget ("count new tests; more or fewer = finding"); "any existing test deleted or weakened = blocker"; "any file in the stat list that no Build bullet explains = finding".
2. **Quality criteria, Q1… — invented fresh for THIS ticket, 4–8 items.** Do not copy a generic list; derive them from what the ticket actually touches. The kind of thinking: a Convex mutation ticket → "every db write happens inside the mutation; args validated with schema validators, not manual checks"; a sync ticket → "the same note edited on two devices — is last-write-wins applied consistently?"; a UI ticket → "loading and error states exist for every new async call". Each must be checkable by reading the diff — no "code should be clean". One Q item is always present when the ticket adds tests: "no test is tautological — its expected value comes from a known-good literal or the spec, not recomputed the way the code computes it, and it goes through the seam the ticket's test budget names".
3. **Standards criteria, S1…S6** — pasted verbatim from `plan/STANDARDS.md` section 5. They are the same for every ticket on purpose: they ask whether the diff is the smallest one that meets acceptance.
4. **Visual criteria, V1… — ONLY if `plan/INDEX.md` has a Design spec row.** From the ticket and the spec, without reading the diff: which design screens this ticket must match, the tokens that are easy to get wrong (exact colors, radii, font per element), and which states must be visible in a screenshot.
5. **Report format** — paste `report-format.md`'s block verbatim, plus: "CHECKS must have one line per G/Q/S/V item."

## Step 4 — adjudicate acceptance

Read the verifier's report (not the code).

- `NOT verified` → decide: environment problem (fix the environment, re-dispatch the verifier), implementation problem (ONE corrective implementer run naming exactly what is wrong and which acceptance line it fails; still wrong after that → STOP and report; do not hand-fix a runaway implementation), or **ticket problem** — the acceptance line describes behavior that never existed (CH5's preview search), or the fix lives behind a fence (CH8's stale Access). A ticket problem goes through the same inline yes/no in Step 1: drop or reword the acceptance line, or approve the fenced fix, record it in CORRECTIONS, continue. Do not block a ticket for a single acceptance line the user can settle in one question.
- Only verified items will be checked `[x]` at close-out, ever. `→ M<n> gate` items stay `[ ]` with that note.

## Step 5 — visual check (conditional)

Runs only when BOTH hold: `plan/INDEX.md` has a Design spec row, AND the project has a `snap` skill at `.claude/skills/snap/`. Otherwise write "visual step skipped: <which condition failed>" in the final report and continue.

1. Update the project's scene list (location per the snap skill) with scenes for what this ticket built, derived from its acceptance items and the design screen IDs. Keep scenes robot-achievable; simulate where needed and note the simulation in the scene.
2. Invoke the `snap` skill with the ticket ID as label. It dispatches the **snapper** role against a sandboxed app instance and reports one line per scene.
3. **The orchestrator judges the images itself** — judging is never delegated. Read every PNG; check new scenes against the V-criteria and the spec, and every pre-existing scene against the previous run (regression net).
4. Confirmed visual drift → corrective implementer run citing the scene and the spec line, then re-snap. Two failed rounds → STOP and report with the artifact link.

Screenshots never justify checking a `(device)` box.

## Step 6 — review and commit

Invoke the `multi-review` skill with `brief <scratchpad path>`, and `thorough` if the ticket touches auth, permissions, payments, data deletion, sync or concurrency, or the brief's size is serious product. It runs reviewer-claude, reviewer-astra, reviewer-sol, reviewer-gemini and CodeRabbit, has the fixer role routing.md names answer every finding, re-checks in rounds (3, or 5 with `thorough`) until the reviewers are satisfied, gates on build + tests, and commits. Never commit red code.

## Step 7 — close out

1. **Ticket file:** `Status: done (<commit hash>)`; acceptance boxes per the "done" definition in ticket-format.md. If any box is `→ M<n> gate`, the report says so.
2. **Ledger:** append one line to `plan/LOG.md` (create it with a header row on first use):
   `<date> · <ID> · tier <S|M|L|UI> · planner <model>/<effort> or none · implementer <model>/<effort as the child reported it> · reviewers that actually ran · <multi-review's LOG string: rounds, scores per reviewer first→last, findings fixed/dropped/declined/to the user> · corrective runs · stuck lines in progress.md · wall time · size +<ins>/−<del> <files> files <new> new · <commit>`
   (`git show --shortstat <commit>` and `git show --diff-filter=A --name-only <commit> | wc -l`). After a few tickets this shows the user which workers earn their cost and how fast the codebase grows.
2b. **Standards:** if the ticket taught a trap (a command, flag, tool or codebase fact that cost a worker a stop or a corrective run), append one dated line to `plan/STANDARDS.md` section 7. Nothing else in that file changes at close-out.
3. Commit the ticket file and ledger: `close <id> ticket`.
3b. **Track branch** (/run-track moved this thread to a `track/…` worktree): items 1–3 commit on the track branch, and nothing is merged into main here — the track's pull request carries everything, and the user merges it. /run-track owns pushing. Skip the rest of 3b.
3c. **Worktree build** (this thread runs in a T3 worktree, see Step 0.4, and the branch is not a `track/…` branch): the code commit from Step 6 sits on the ticket branch. Items 1–3 happen in the main checkout, never on the branch, so two parallel builds do not both append to `plan/LOG.md` and conflict. The main checkout is the parent directory of `git rev-parse --git-common-dir`. In order: `git -C <main> status --porcelain` must be empty (else stop and ask); `git -C <main> merge --no-ff <ticket branch>` — a conflict here is the price of parallel builds, resolve it by intent and ask the user if unsure; then items 1–3 in the main checkout; then `git worktree remove <this worktree>` and `git branch -d <ticket branch>`.
4. **Report in plain English:** what was built; which models ran, from the spawn echoes, and any fallback or substitution; where reviewers agreed and disagreed; what was noticed but deliberately left alone; whether this ticket completes a milestone, in which case remind the user to perform the gate themselves.
5. **What to learn** — one short paragraph on the single most non-obvious decision in this ticket's code: what was done and why, in plain English, defining any term the first time. This is the user's lesson from the ticket, not a summary of the work.
