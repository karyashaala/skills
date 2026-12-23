# Routing — which worker plans, builds, verifies, reviews and fixes a ticket

Read with `workers.md` (model ids live there, never here). The orchestrator picks the tier at
Step 0 of a ticket, writes `tier + one-line reason` into `.scratch/orchestrate/STATE.md`, and
repeats it in the LOG line. Override the table by judgment when the signals and the ticket
disagree; say why.

## Tiers

| Tier | Signals (any two) | Implementer / effort | Planner first? | Review |
|---|---|---|---|---|
| **S** mechanical | ≤ 5 files cited; one package; no new behavior (rename, config, copy, a flag, docs); Build fits in 3 lines | implementer-sol, high (medium for text-only) | no | normal |
| **M** standard | new behavior behind an existing seam; 1–2 packages; tests at one seam; drift check all `ok` | implementer-astra, high | only if the drift check marked a cited file `touched`, or the ticket has an Escape hatch | normal |
| **L** hard | contracts, migrations, orchestration-v2, Effect services, concurrency, auth, > 2 packages, `Effort: xhigh`, or a plan-critic flag | implementer-astra, xhigh | always; the plan is judged by the main orchestrator, not a sub-orchestrator | `thorough` |
| **UI** | most cited files are under `apps/web/src/components|routes|hooks` or `apps/mobile/src/features` | implementer-ui, high (xhigh only if the ticket says) | when > 3 files are cited or a new screen or route is added | normal; `thorough` if it touches persisted state |

Mixed tickets (server + one client): if S or M, one implementer run. Otherwise two runs in order,
server phase routed as M/L and client phase as UI, the second told exactly what the first built.

## What each model is for

- **Codex Sol** (implementer-sol, reviewer-sol, snapper). Fast and literal. Good at bounded
  edits from a checklist. Weak at stopping: when blocked it tries alternative after alternative
  and ends up solving a different problem. Give it phases, the mailbox, and the stop rule; never
  give it an open design question.
- **Codex Astra** (implementer-astra, reviewer-astra, verifier, deep-diver). Stronger reasoning;
  the best Codex at server and Effect code and at finding ticket-vs-code gaps while planning.
  Shares Sol's blind spots (same vendor), so a review always has a Claude seat and a Google seat too. Can
  drift into "improvements"; fence it with the plan it proposed.
- **Codex Terra** (plan-critic). Cheap second opinion on a plan.
- **Claude Opus 5.5** (implementer-ui, sub-orchestrator; reviewer-claude only on Fable-written code or when Fable is out).
  Best at React and React Native structure and at judging other workers' reports. Draws on the
  full Claude allowance, which is why it orchestrates tickets instead of Fable. Died once on
  repeated API errors mid-task (2026-09-06): when an Opus child ends `error`, inspect
  `git status --short` for half-done wiring before deciding anything.
- **Claude Fable 5.2** (effort high at most; main orchestrator, reviewer-claude, verifier when
  Claude matters). The strongest judge and strictest reviewer; the scarce pool. Spend it on
  judgement, never on typing code.
- **Google Gemini 4 Neon** (reviewer-gemini; added 2026-12-22). The third model vendor, so its
  blind spots differ from both Claude's and the two Codex seats'. Review only. Its strengths
  here are still unknown; multi-review's report says how many of its findings held up. Runs on
  the Google One plan's quota.
- **CodeRabbit.** The only reviewer that is a review tool, not an agent seat. Free tier: about 3
  reviews per hour, 150-file cap. Its loss is a stated confidence drop, never a footnote.

## Approach discussion (the planner)

When the tier table says so, and for any ticket whose sibling tickets' CORRECTIONS rows show two
or more implementer stops. The planner is the same role and effort as the implementer that will
build, so the plan and the build share one brain. Prompt:

> Do not write code. Read plan/INDEX.md, AGENTS.md, plan/STANDARDS.md, and the ticket at
> <path>. Report, in at most 60 lines: (1) the steps you would take, in order, each naming the
> files and symbols it touches; (2) every ticket sentence that does not match the tree, quoting
> both; (3) what you would reuse versus add, simplest option first, and the next-simplest you
> rejected; (4) where you expect to be tempted to go beyond the ticket; (5) questions you need
> answered before starting. End with the standard report block, VERDICT = pass if the ticket is
> buildable as written.

Judging the plan (the orchestrator, from the report only): reject any step that crosses a "Not in
this ticket" fence; where (3) shows a simpler option, require it; settle every (2) gap, with one
inline yes/no to the user if it changes what the ticket builds; answer (5). Then spawn the implementer
with the approved steps quoted under "Approved plan" and the sentence: "Deviate from this plan
only by stopping and reporting." A second planning round happens only when the plan is wrong,
never to polish it.

## Sub-orchestrator (Opus) — when

Default for every ticket. It keeps the main thread lean (the only compaction lever the
orchestrator has) and moves orchestration tokens off the Fable pool. The main thread orchestrates
directly only when: the user asked for it; a sub-orchestrator already failed twice on this ticket;
the ticket touches the live install, release infrastructure, or is the cutover (RF13); or the
live dispatch backend cannot nest children (verify on first use). For tier L the
main thread always runs the planner and judges the plan itself, then hands the approved plan to
the sub-orchestrator.

## Verifier

Codex Astra by default (cheap on the Claude pool, and the RF02/RF03/RF05 verifications were
sound). Fable when the acceptance exercises the Claude provider or the app's Claude session, or
when a Codex verifier already failed to settle an item. One verifier per ticket; it owns the
sandbox and every PID it starts.

## Fixer

By what the finding touches: UI → implementer-ui; server, contracts, client-runtime →
implementer-astra (high); mechanical or single-file → implementer-sol (medium). A fix of at most
ten lines at the cited lines may be made by the orchestrator itself. Never refactor beyond the
finding.

## Reviewers

Always reviewer-claude + reviewer-astra + reviewer-sol + reviewer-gemini, plus
reviewer-coderabbit in round 1, all spawned together before any is collected. Later rounds
re-run the four agent seats only.
Disagreements are settled in rounds, not by refuters (multi-review Steps 4–5). `thorough` (5
rounds instead of 3, xhigh) when the tier says so or the diff touches auth, permissions, data
deletion, sync, concurrency, or migrations.

## Effort notes

- Codex: `xhigh` only for tier L and `Effort: xhigh` tickets; `high` is the working default;
  `medium` for text-only work. A child may self-report lower than requested; log it.
- Claude: `high` is the default everywhere. `xhigh` only when the ticket says so or the planner
  found three or more ticket-vs-code gaps.
