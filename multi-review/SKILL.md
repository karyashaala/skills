---
name: multi-review
description: Review and commit the uncommitted changes in rounds — four agent reviewers (one Claude seat, two Codex seats, one Google seat) plus CodeRabbit in round 1, one ledger of findings with stable ids, the fixer answers every finding (fix, disagree with evidence, or decline as out of scope), each reviewer re-checks only the changed code and its own findings, a score out of 10 per reviewer per round, build + test gate, one commit. Called by /build and /run-track; also usable standalone. Pass `thorough` or `brief <path>`.
disable-model-invocation: true
---

Run the full post-implementation review-and-commit flow on the current uncommitted changes. Follow the steps in order. The shape comes from tstack's council and sol-loop skills (the user, 2026-10-30): review in rounds until the reviewers are satisfied, and keep a ledger so nothing gets lost between rounds.

Read first, every run: `~/.claude/skills/_pipeline/workers.md` (roles, dispatch, failure rules) and `~/.claude/skills/_pipeline/report-format.md` (reviewer, fixer and re-check formats).

Arguments:
- none = normal run. Budget: 3 rounds.
- `thorough` = riskier or larger changes (auth, permissions, data loss or deletion, sync, concurrency, migrations): budget 5 rounds, the agent reviewers run at the `thorough` effort in workers.md and are told to be exhaustive.
- `brief <path>` = use the review brief /build wrote. If none is given, the orchestrator writes one in Step 1 — reviews never run without a brief.

**The orchestrator (this session) is judge, never reviewer.** Size gate: under ~200 changed lines it may read the diff once while writing the brief; over that, only `git diff --stat` and worker reports. It opens a file only to settle a specific finding (Step 5), and only the cited region (±30 lines). All line-by-line reading is done by workers.

**Its other job is fighting scope creep.** Repeated reviews tend to ask for more each round. A finding that asks for something the brief's criteria do not (a new feature, a refactor, tests beyond the budget, a different design the ticket did not ask for) is declined as out of scope and listed as a follow-up, never fixed. If a round grew the diff beyond what its findings needed, cut first.

## Context hygiene — what each worker is allowed to see

Independence is a property of what reaches each worker, not a sentence in this file. A delegated child is a brand-new thread whose entire history is the one prompt we pass, so the only leak paths are the ones the orchestrator creates. Rules:

1. **The prompt is the literal text below plus the brief path, then workers.md's stop rule.** Reviewers get no mailbox obligations (mailbox.md names who does; the fixer does). No "the implementer said…", no "I think the bug is in…", no summary of the ticket's history.
2. **The brief states what to check, never what anyone claims happened.** No implementer summary, test counts, "N/N pass", corrective-run narrative, or orchestrator opinions. A suspicion becomes a neutral question ("is the null case in X handled?").
3. **Round 1 is fully clean. From round 2 on there is one deliberate exception:** a reviewer sees its own findings from the ledger together with the fixer's reply to each (fixed, disagree with evidence, or declined). Never another reviewer's findings, never the implementer's summary, never test counts. This is council's debate (the user chose it 2026-10-30 over separate refuters); the evidence rule in Step 4 and the "check it yourself" rule in Step 5 are what keep a confident reply from talking a real bug away.
4. **Nothing a reviewer produced is written into the worktree while any reviewer is still running.** CodeRabbit's output, worker reports and the ledger go to `/tmp/multi-review-<ID>/`, never `.scratch/` — reviewers run in the worktree and `.scratch/` is readable. Move artifacts into `.scratch/` afterwards if you want to keep them.
5. **The fixer sees findings, not their authors.** Ledger ids and claims only; the reviewer tags live in the ledger file, which no worker reads.
6. **Spawn every parallel worker before awaiting any.** An await in between is the moment a result exists to leak.

## Step 0 — sanity check

`git status` and `git diff --stat`. No uncommitted changes → tell the user there is nothing to review and stop. Create `/tmp/multi-review-<ID>/` (`<ID>` = the ticket id, or a short slug standalone).

## Step 1 — ensure a review brief exists

If a brief path was passed, use it — but first grep it for claims (`pass`, `verified`, `implementer`, `summary`) and cut any that slipped in; the brief obeys hygiene rule 2 no matter who wrote it. Otherwise write one to the scratchpad now. Inputs: the stat list, the commit or ticket context, CLAUDE.md, and — under the size gate — the diff. It contains:

1. **Quality criteria invented for THIS change, Q1… (4–8 items)** — derived from what was touched, each concretely checkable in a diff (e.g. "new Convex mutation: args validated with schema validators, all writes inside the mutation" — never "code should be clean"). If the user named a ticket, add the goal-adherence checklist from that ticket as in /build Step 3.
2. **Standards criteria S1…S6** pasted verbatim from the repo's `plan/STANDARDS.md` section 5, when that file exists.
3. **The reviewer format** from `report-format.md`, verbatim.

## Step 2 — round 1: five independent reviews, in parallel

Snapshot the tree first (the snapshot is what later rounds diff against; it never touches the real index):

```bash
idx=/tmp/multi-review-<ID>/index; cp "$(git rev-parse --git-path index)" "$idx"
GIT_INDEX_FILE="$idx" git add -A && GIT_INDEX_FILE="$idx" git write-tree   # prints <tree-1>
```

Then spawn all five at once so none waits on another. None of them is the orchestrator.

1. **reviewer-coderabbit** — background CLI command from the repo root (see workers.md), output redirected to `/tmp/multi-review-<ID>/coderabbit.txt`. Rate-limited or failed → say so and continue. It is the only reviewer that is a review tool rather than an agent, so its loss is a real confidence drop — name it in the report. It runs in round 1 only; it cannot answer replies.
2. **reviewer-claude**, **reviewer-astra**, **reviewer-sol**, **reviewer-gemini** — the same prompt, each independently:
   > You are an independent code reviewer. You did not write this code. Read the brief at \<path\>. Run `git status --short` and `git diff`, and read every untracked file in full — new files are part of the change. Review every hunk of the uncommitted changes for correctness bugs first (concrete misbehavior, not style), then against each brief criterion. Assume the author was confident and wrong somewhere; look hardest at the places the diff treats as obvious. Check every S item in the brief against plan/STANDARDS.md: a simpler design that meets the same acceptance is a finding. Your inputs are the brief, the ticket it names, AGENTS.md, and the code — do not read anything else under `.scratch/` or `/tmp`. Do not fix anything. End with a score out of 10 for the change as it stands. Report in the brief's exact format.

With `thorough`, append: "Be exhaustive — check every hunk against every criterion; include lower-confidence findings but mark them." Do NOT invoke the built-in `code-review` skill for any reviewer — its agents carry neither the brief nor the report format.

Failure rules are in workers.md: one reviewer down → continue with lower confidence, stated; every agent reviewer down → stop. A rejected model id → the fallback in workers.md.

## Step 3 — the ledger (orchestrator, reports only)

Write `/tmp/multi-review-<ID>/ledger.md` from the reports. Deduplicate findings that point at the same code and make the same claim; give each a stable id (`R1-1`, `R1-2`… — the round it was raised in, then a number) that never changes. One line per finding:

`<id> · <reviewer(s)> · <file>:<line> · blocker|bug|nit · <claim> · <status> · <replies>`

Status is one of `open`, `fixed`, `disagree`, `declined`, `resolved`, `still open`, `stuck`. Nits go straight to the final report unless the fix is a zero-risk one-liner. A finding two or more reviewers raised is still answered by the fixer like any other; agreement between reviewers is evidence, not proof. Record each reviewer's score per round in the ledger too; a reviewer that gives no score gets `no score` — never invent one.

No blocker or bug open → skip to Step 6.

## Step 4 — the fixer answers every open finding

Dispatch ONE **fixer** run (routing.md picks the role by what the findings touch; findings in two areas → one run per area, in sequence, never in parallel). Prompt, followed by the findings as `<id> · <file>:<line> · <severity> · <claim>` lines (no reviewer names, hygiene rule 5), then the stop rule:

> You are answering code-review findings on the uncommitted changes in this checkout. Read the brief at \<path\>. For each finding below, check the claim against the code yourself, then do exactly one: **fixed** — the smallest change that resolves it; prefer deleting or narrowing code over adding a lock, cache, helper or option; add a test only if the brief's test budget names it. **disagree** — the code is already right; give evidence: a file:line that handles the case, a test that covers it, or a command and its output. "I think it's fine" is not evidence. **declined** — real, but outside what the brief asks for; name the brief item or fence it falls outside of. Never agree just to end the review, and never disagree to avoid work. Do not touch code no finding names. Run the targeted tests for the files you changed. Report in the fixer format.

Then update the ledger with each reply. Check every `declined` against the brief yourself (it is a scope call, which is the orchestrator's job): agree → it stays declined and goes to the report as a follow-up; disagree → it goes back to the fixer once as `open`.

## Step 5 — next round (re-check)

Start a round only if budget remains AND a finding is `fixed`, `disagree` or `still open`, or the fixes changed behavior code. Snapshot the tree again (same commands as Step 2, giving `<tree-n>`). Then spawn every agent reviewer at once, each with its own prompt:

> You are re-checking the uncommitted changes you reviewed earlier. Read the brief at \<path\>. Your findings from earlier rounds and the author's reply to each are below. The changes since your last round are `git diff <tree-previous> <tree-n>`. Do exactly three things: (1) for each of your findings, reply `resolved` or `still open: <reason>` — a `disagree` reply is resolved only when you have checked its evidence against the code yourself and it holds; do not accept an argument you have not checked, and do not hold a finding out of stubbornness when the evidence is right; (2) review only the changed code for new correctness bugs; (3) score the change as it now stands, out of 10. Do not raise findings on code that did not change. Report in the re-check format.

A reviewer with no findings of its own still runs: it checks the changed code and scores. Merge the replies into the ledger (new findings get `R<n>-<k>` ids); a finding several reviewers raised stays `still open` while any one of them holds it. Then:

- **Satisfied** — no blocker or bug is `open`, `still open`, `disagree` or `stuck`. Go to Step 6.
- **Only nits and `stuck` findings remain** → ask about the stuck ones (below), then Step 6.
- **A finding went back and forth twice** (the fixer disagreed, the reviewer held it, twice) → `stuck`. Do not run a third exchange on it. A CodeRabbit finding the fixer disagreed with is decided by the orchestrator at once, from the fixer's evidence and a spot-read of the cited lines, because CodeRabbit cannot answer.
- **Otherwise**, and budget remains → back to Step 4 with the open findings.
- **Budget spent with a blocker or bug still open** → that is not approval. Mark every open one `stuck` and ask (below) before Step 6.

`stuck` findings go to the user: one AskUserQuestion, each finding as both sides in two or three plain-English lines (the reviewer's claim, the fixer's evidence) and the orchestrator's recommendation. Under /run-track the sub-orchestrator asks it in its own thread; it does not use up the ticket's one inline approval, which is for changing what the ticket builds. The user's answer is final: fix it (one more fixer run, no further round) or leave it (listed in the report as accepted by the user).

## Step 6 — gate before committing

Detect the project's build and test commands rather than assuming a language: CLAUDE.md, then `package.json` scripts, `Makefile`, `go.mod` (`go build ./...` + `go test ./...`), `Cargo.toml`, `pyproject.toml`, etc. Run the build and the tests the repo's rules allow (in this repo: targeted tests, lint and typecheck for the changed scope; never repo-wide).

- Anything fails → one fixer run naming the failure, then re-run. A fix that changes behavior code counts as a change the reviewers have not seen: if budget remains, run one more re-check round on it; if not, say so in the report.
- Cannot be made green → **stop and report — never commit red code.**
- No build or test command exists → say so in the report instead of pretending the gate passed.

## Step 7 — commit

Stage all the uncommitted work (implementation + review fixes) and commit as one commit. Match the repo's existing style: short, lowercase, descriptive message.

## Step 8 — report to the user (plain English)

- Which models actually reviewed, from the spawn echoes, and that the orchestrator only judged.
- Any reviewer skipped, rate-limited, substituted, or run through the fallback path.
- The score table — one row per reviewer, named by the model in its spawn echo, one column per round:
  ```
  Rounds: 2
  | Reviewer | Round 1 | Round 2 |
  | <Claude seat's model> | 6/10 | 9/10 |
  | <Codex seat's model>  | 7/10 | 9/10 |
  | <Codex seat's model>  | 8/10 | 9/10 |
  | <Google seat's model> | 7/10 | 9/10 |
  ```
- The Google seat is new (2026-12-22): one line on how many of its findings were fixed and how many were dropped or declined, so the user can judge whether it earns its seat.
- What was fixed; which findings ended `resolved` on the fixer's evidence and what the evidence was; which were declined as out of scope (the follow-up list); which went to the user and what they decided.
- Test results and the commit hash.
- For the caller's LOG line, one compact string: `rounds <n> · scores <reviewer> <r1>→<rN>, … · findings <fixed> fixed / <resolved-by-evidence> dropped / <declined> declined / <stuck> to the user`.
