---
name: run-track
description: Run a whole track of plan tickets end to end — routes each ticket to the right worker by difficulty, discusses the approach first when a ticket is hard, watches workers mid-flight, reviews in rounds with /multi-review, commits and closes out, one ticket at a time, in its own worktree on a `track/…` branch with one draft pull request per milestone that the user merges, with state on disk so a new thread can resume. Pass a track prefix or ticket IDs, e.g. `/run-track RF` or `/run-track RF09 RF12`, or `resume`.
disable-model-invocation: true
---

Orchestrate every ticket in a track. `/build` is the per-ticket procedure; this skill decides who
builds each ticket, discusses the approach first when needed, watches the workers while they
run, keeps the main thread lean, and leaves state on disk so a fresh thread continues where this
one stopped. The orchestrator judges and routes; it never writes feature code.

Read first, every run, and again after any context summarization (a summary drops details; these
files are the source of truth):
1. this file
2. `~/.claude/skills/_pipeline/workers.md` — roles, models, the live dispatch backend, stop rule
3. `~/.claude/skills/_pipeline/routing.md` — which worker, which effort, planner or not, sub-orchestrator or not
4. `~/.claude/skills/_pipeline/mailbox.md` — mid-flight check-ins
4b. `~/.claude/skills/_pipeline/limits.md` — usage limits: prevent, detect, pause, wake, resume
5. `~/.claude/skills/build/SKILL.md` and `~/.claude/skills/multi-review/SKILL.md` — the per-ticket steps
6. `plan/INDEX.md`, `plan/STANDARDS.md`, and `.scratch/orchestrate/STATE.md` when it exists

## The user's standing instructions (2026-10-17) — why this skill exists

- One command runs the whole track; the user is not watching in real time.
- Every worker is a child thread in the app (sidebar-visible). Not the Workflow tool: it hides
  Codex children from the Agents panel (decision 2026-10-11).
- A Codex worker implements, chosen by difficulty; the orchestrator picks the reasoning
  effort. A Claude worker implements UI (models: workers.md). Hard or wander-prone tickets: discuss the approach first (the
  planner), then implement the approved plan. While a worker runs, ask what it is doing, has
  done, will do next, and whether it is stuck. Codex keeps trying unnecessary things to finish;
  stop that early.
- Review every ticket in council-style rounds with /multi-review (seats in workers.md); fixes
  go to the fixer role routing.md picks.
- (2026-10-30) Each run works in its own worktree on a `track/<prefix>-m<n>` branch, pushes after
  every ticket, and keeps one draft pull request per milestone; the user merges it as part of the
  milestone gate, so `main` only gets code CI has already passed. Pushing that branch and opening
  that PR is the user's standing request (AGENTS.md: no PR unless asked; this is the ask).
- A per-ticket sub-orchestrator may run the ticket: give it full instructions, have it
  spawn its own children, and have it report back; wake it for updates.
- Keep tokens under control: lean main thread, avoid session-limit hits, state on disk so
  summarization loses nothing.
- Coding standards live in `plan/STANDARDS.md`: simplest approach, no re-implementation, no
  bloat; keep them current as traps are discovered; measure how complicated the codebase gets.
- The user is a beginner: each ticket's final report carries one plain-English lesson.

## What the orchestrator cannot do (say so; never pretend)

- It cannot invoke `/compact` or `/clear`. Context is summarized automatically; the defenses are
  sub-orchestrators (per-ticket churn stays in their threads), reports instead of diffs, and
  STATE.md. the user can run `/compact` between tickets or start a new `/run-track resume` thread.
- It reaches a running child only through `t3_thread_send` steer (Backend B); otherwise the
  mailbox is the channel, and it stays the record either way.
- It cannot decide for the user: a change to what a ticket builds is one inline yes/no, recorded in
  `plan/CORRECTIONS.md`; a second stop on the same ticket blocks it.

## Step 0 — orient (once per run)

1. `plan/INDEX.md` → the track's build order. Arguments: a prefix (`RF` = every `open` or
   `in progress` ticket of that track, INDEX order), explicit IDs (that order), `resume`
   (continue from STATE.md). No INDEX → tell the user to run /plan and stop. In the main checkout,
   read `plan/` from `main` (`git show main:<path>`), whatever branch is checked out there: the
   worktree in item 1b is built from `main`. The queue for this run
   is the tickets of ONE milestone (the `Milestone:` line of the first queued ticket); later
   milestones are a later run, because the user's gate comes before the merge.
1b. **Move into the track's worktree — before any child is spawned.** A delegated child copies
   this thread's worktree when it is created (`makeSubagentChildThread` in the app's
   `apps/server/src/orchestration-v2/SubagentProjection.ts`), so a move after the first spawn
   leaves that child in the old folder. `git rev-parse --git-dir` vs `--git-common-dir` (same
   path = main checkout):
   - `resume` and STATE.md has no `branch:` line → the run started before 2026-10-30: finish it
     where it is, the old way (commits on its current branch, no push, no PR), skip this item
     and item 5b, and say so.
   - already in a worktree on a `track/…` branch → stay (a resume, or the handoff just ran).
   - in a worktree on any other branch → stop and ask the user; the run would commit to that branch.
   - in the main checkout →
     1. When the main checkout is on `main`, `git status --short -- plan/` must be empty: the
        worktree starts from committed `main`, so uncommitted ticket edits would be left behind. The user's other uncommitted work there is
        fine; the move leaves it untouched.
     2. Branch `track/<prefix>-m<n>`, lowercase (`track/pb-m14`; explicit IDs use the first
        ID's prefix). It already exists (`git rev-parse --verify --quiet refs/heads/<branch>`) →
        `git worktree list` shows where; tell the user to resume from the thread in that worktree,
        and stop.
     3. `t3_worktree_handoff` with `branch`, `baseRef: "main"`, `startFromOrigin: false` (local
        `main` holds the plan commits), and `continuationPrompt`: "Continue /run-track <args> in
        this worktree; the handoff is done. Re-read ~/.claude/skills/run-track/SKILL.md and
        continue at Step 0 item 2." It must be the last call of the turn. The project's setup
        script installs packages in the new worktree.
   - no ChatAndCode tools (Backend C) → tell the user to start the run from a worktree thread, and
     stop.
2. Backend: ToolSearch per workers.md; say which one is live. The first time a backend is used,
   verify that a child can spawn children: spawn a trivial sub-orchestrator whose only job is to
   spawn a trivial implementer-sol child ("reply with the word pong") and relay the answer. Record the result
   in STATE.md and in the "Verify on first use" list below so it is never re-checked.
2b. Limits: run `~/.claude/skills/_pipeline/claude-limits.sh`; write the result (or its
   one-line reason) into STATE.md's `limits:` line; apply limits.md section 1 before the first
   spawn. Blind is allowed; the pacing rules in limits.md section 2 still hold.
3. `git status --short` must be clean; unrelated work is committed separately first (/build
   Step 0.4). `git rev-parse --git-dir` vs `--git-common-dir` says whether this is a worktree.
4. **One ticket at a time in this thread.** Two implementers in one checkout commit each other's
   edits (CH2 ∥ V07 on 2026-09-14; RF08 + RF11 landed in one 60-file commit, 814c5993f7, on
   2026-10-12). A parallel lane is a second `/run-track` thread; it moves into its own worktree
   by item 1b like this one.
5. Write `.scratch/orchestrate/STATE.md` (create the folder; it is gitignored via
   `.git/info/exclude`) and rewrite it at every status change — it is the resume point:
   ```
   track: <prefix> · milestone: M<n> · backend: B|C · nesting verified: yes|no|unknown · started: <date>
   branch: track/<prefix>-m<n> · worktree: <path> · pr: <url | none yet> · last push: <sha | none> · ci: green|red|pending|none
   main at branch point: <n> commits not on origin/main (<subjects> | none)
   queue: one line per ticket — <ID> <status> <tier> <note>
     status: queued | planning | implementing | verifying | reviewing | fixing | closing | done <sha> | blocked <why> | paused <why>
   current: <ID> · children: <thread id + role + model> · pending decision: <text | none>
   limits: claude 5h <n>% resets <time> · 7d <n>% resets <time> · fable <n>% | blind (<reason>) · codex: <note>
   last update: <date HH:MM> · session-limit events: <list | none>
   ```

## Step 1 — per ticket

1. **Pre-flight** = /build Step 0: ticket `open`, dependencies `done`, drift script clean, not a
   stub; set Status `in progress`. Route with routing.md; write tier + reason into STATE.md.
   Create `.scratch/orchestrate/<ID>/` with an empty `inbox.md`.
2. **Tier L only:** run the planner from this thread (routing.md prompt), judge the plan, settle
   gaps (inline yes/no with the user when they change what the ticket builds), write the approved
   steps to `.scratch/orchestrate/<ID>/plan.md`.
3. **Dispatch:**
   - default: spawn the **sub-orchestrator** with the template below, arm the Monitor on its
     `orchestrator-progress.md` (mailbox.md), end the turn. Its INTERIM status blocks arrive as
     messages; read them, answer `stuck` lines through its `inbox.md`, do nothing else between.
   - direct (routing.md exceptions): run /build Steps 1–6 yourself with routing.md's roles, the
     planner where the tier says, mailbox obligations in every prompt, a Monitor per worker.
4. **Escalations.** A sub-orchestrator asks the user with AskUserQuestion in its own thread; the app
   surfaces that as `needs-human-input`: tell the user which child to open in the sidebar. If that
   path proves broken on first use, the fallback is an `ESCALATION` FINAL report, the question
   asked from this thread, and a re-spawn with "Resumed run: read progress.md and `git status`,
   keep what is right, continue" plus the decision quoted. One inline approval per ticket; the
   second stop on the same ticket means the ticket is wrong: Status `blocked (<why>)`, next ticket.
5. **Close-out** (this thread, even when a sub-orchestrator built the ticket): confirm the commit
   exists and the tree is clean; ticket Status `done (<sha>)` with boxes per ticket-format.md;
   LOG line per /build Step 7 plus `· size +<ins>/−<del> <files> files <new> new`
   (`git show --shortstat <sha>` and `git show --diff-filter=A --name-only <sha>`); append any
   trap the ticket taught to `plan/STANDARDS.md` section 7 (one dated line); commit plan files
   as `close <ID> ticket` on the track branch; STATE.md → `done <sha>`; then push and update the
   pull request (item 5b); then the plain-English lesson for the user.
5b. **Push and pull request** (this thread only; children never push, open or watch the PR):
   1. CI of the previous push, read once (skip while STATE.md says `pr: none yet`): `gh pr checks <n>`. Exit 0
      green; exit 8 pending — fine, the push below supersedes it (ci.yml cancels a PR's older
      run, and the new run tests both tickets); exit 1 failing → fix before pushing: save
      `gh run view <run-id> --log-failed | tail -200` to `.scratch/orchestrate/ci-<sha>.log`,
      spawn the fixer role routing.md names for the failing area ("make this CI job pass;
      touch nothing else", the log path, the stop rule), then /multi-review with a three-line
      brief (the failing job, "fixes exactly that failure and nothing else", S1–S6); it commits.
      Two failed fix attempts on the same job → stop the run and tell the user.
   2. `git push -u origin <branch>` — a plain push, never a force: the branch only grows.
   3. STATE.md says `pr: none yet` (the first ticket that committed; a blocked first ticket
      leaves it for the next): open the PR as a draft, by the file-pr skill's rules for title and
      description except the draft (CI runs on drafts here, there are no review bots to wait
      for, and a draft cannot be merged half-done): `gh pr create --draft --base main --head
      <branch> --title "<conventional title for the milestone>" --body-file <file>`. Then
      `link_pull_request` with its URL, and write the URL into STATE.md.
   4. Every ticket: rewrite the description, never a comment (`gh pr edit <n> --body-file
      <file>`): the problem this milestone solves in one or two sentences (from
      `plan/02-milestones.md`), then how; `## Tickets`, one line each —
      `- [x] <ID> <title> — <sha> · rounds <n> · <reviewer> <r1>→<rN>/10, …` and
      `- [ ] <ID> <title>` for queued ones; the STATE.md `main at branch point` commits, if
      any, as "also carries"; `## Milestone gate` with the `→ M<n> gate` boxes so far; last,
      `Created with <models that wrote the code> in Claude Code via ChatAndCode.` and the
      harness's pull request attribution line.
6. **Between tickets:** one message to the user, five lines or fewer, then straight on.

## Session limits — Claude or Codex, orchestrator or child

Everything is in `_pipeline/limits.md`; the short form: read the windows before every Claude
spawn when the script has a token; never more than two Claude children at once; on a hit,
snapshot the dirty tree to a patch, mark the step `paused` in STATE.md, keep the other
provider's steps going, set the alarm (a scheduled task, Backend B) when the reset is within six
hours, and end the turn with one line for the user. `resume` reads finished children's reports
with `task_status`, reads report files for children whose
parent died, and re-spawns dead workers with the resumed-run preamble. The orchestrator cannot
notice its own death; STATE.md and the report files are what make a dead orchestrator cheap.

## Sub-orchestrator prompt (role `sub-orchestrator` in workers.md) — fill every <…>

> You are the sub-orchestrator for ticket <ID> in <worktree path>. Read, in this order:
> ~/.claude/skills/run-track/SKILL.md, ~/.claude/skills/_pipeline/workers.md, routing.md,
> mailbox.md, report-format.md, ticket-format.md, ~/.claude/skills/build/SKILL.md,
> ~/.claude/skills/multi-review/SKILL.md, plan/INDEX.md, plan/STANDARDS.md, and the ticket at
> <ticket path>. Tier: <tier> (<reason>). <Tier L: "Approved plan, deviate only by stopping:" +
> the steps. Otherwise: "Run the planner first if routing.md says so for this tier.">
> Run /build Steps 1–6 for this ticket exactly, with these rules. You judge and route; you never
> write feature code (a fix of at most ten lines at a cited line is allowed). Every worker is a
> child thread spawned with the roles in workers.md; every prompt carries the mailbox obligations
> and the stop rule. Never push, open, edit or watch a pull request. Your folder is <.scratch/orchestrate/<ID> path>; keep
> `orchestrator-progress.md` there and read `inbox.md` before each step. Decide alone anything
> about HOW the ticket meets its acceptance. Anything that changes WHAT it builds, crosses a
> fence, or touches a contract, a D-record or a gate: ask the user with AskUserQuestion, one
> plain-English yes/no with the exact deviation and a recommendation, and record a yes in
> plan/CORRECTIONS.md as /build Step 1 describes. One approval per ticket; a second stop means
> FINAL with VERDICT fail and the reason. A stuck-finding question from /multi-review is not a
> stop and does not use the approval. Every time you end a turn to wait for a child, end with
> the status block from mailbox.md marked INTERIM. Never end a turn while a background command you need is
> still running: a delegated thread's background commands are killed when its turn ends, and
> nothing wakes it. Run long commands such as `vp run check:changed` in the foreground with the Bash
> timeout at 600000; if one moves to the background, keep the turn alive with a foreground wait
> loop until it exits. Set any usage-limit alarm with `schedule_task` bound to your thread
> (limits.md section 4), never a background sleep. When the review has committed, end with
> FINAL: the commit sha; which models actually ran, from the spawn echoes; /multi-review's LOG
> string (rounds, scores, findings fixed / dropped / declined / to the user); corrective runs; what you noticed and left alone; one plain-English lesson for a
> beginner. Do not do the close-out (ticket Status, LOG, plan commit); the main thread does it.
> <stop rule from workers.md, verbatim>

## Token discipline

- This thread holds reports, stats and decisions; never a diff, never a file dump. The /build
  size gate applies to sub-orchestrators too.
- Everything per ticket lives in `.scratch/orchestrate/<ID>/`; a new thread can reconstruct a
  ticket from it plus STATE.md and the ticket file.
- A run ends at its milestone (End of track). For the next milestone the user starts a new
  `/run-track` thread; it gets its own branch and worktree. A `/run-track resume` for an
  unfinished run must be typed in a thread that lives in that run's worktree (the user picks the
  worktree when starting the thread in the app). After any summarization notice, re-read the list at
  the top of this file before the next action.
- Parallel reviewers are spawned together; parallel implementers never (Step 0.4).

## End of track — the pull request, then the gate

1. **Up to date with main.** `git fetch origin` and `git rev-list --count HEAD..origin/main`.
   Above 0 → `git merge --no-edit origin/main` (a merge commit, never a rebase: rebasing gives
   every commit a new id, and the ticket files record `done (<sha>)`, which the next run's drift
   check looks for), run the targeted checks for files the merge touched, push. A conflict →
   resolve by intent; ask the user when unsure.
2. **Watch.** Handle any failing check first (item 5b.1), then `watch_pull_request` and end the
   turn, by the babysit-pr skill's rules — except its rebase: bring in `main` with item 1's
   merge instead. Woken by a failure → item 5b.1, push, watch again.
   Woken by a comment → read it; the user's comments are instructions. Woken by checks passing →
   item 1 again if `main` moved, else `gh pr ready <n>`, then `unwatch_pull_request`.
3. **Then the report below, and stop.** Never merge; the user merges after the gate. Tell the user to
   use **Create a merge commit** on GitHub, not squash or rebase, for the same reason as item 1.
4. **When the user says it is merged:** update local `main` — not checked out anywhere →
   `git fetch origin main:main`; checked out and clean there → `git -C <that checkout> merge
   --ff-only origin/main`; checked out with uncommitted changes → tell the user and leave it; local
   `main` has plan commits `origin/main` lacks (a fast-forward fails) → tell the user and offer
   `git merge origin/main` on `main`, never a reset. Then ask the user before cleaning up. First copy
   this worktree's `.scratch/orchestrate/` to `<main checkout>/.scratch/orchestrate-archive/<branch>/`:
   `git worktree remove` deletes ignored files without asking. Then, from the main checkout:
   `git worktree remove <path>` and `git branch -d <branch>`. Both refuse when tracked or
   untracked work would be lost; never force either. This
   thread lives in that worktree, so it is the last thing the thread does.

Milestone gate: list the `→ M<n> gate` boxes the user must check on real devices. Size report: run
the command in plan/STANDARDS.md section 6, paste the top-ten table, and propose a
simplification ticket for anything the rule there flags. Then the track's one lesson: the most
non-obvious thing it taught about the codebase, in plain English.

## Verify on first use — write the answer into STATE.md, then update this list

- Backend B: `delegate_task` field names (yes, 2026-10-23, recorded in workers.md); a child can
  spawn children (yes, 2026-10-23: Opus probe spawned a Sol child, relayed "pong"); completion
  wakes this thread as a "reached a terminal state" message (yes); `t3_thread_send` `steer`
  reaches a Codex child mid-turn (yes, 2026-10-23); a sub-orchestrator's INTERIM turn ends arrive
  here as messages (no, 2026-10-26 PB1–PB4; yes, 2026-11-11 T-M0: each INTERIM turn end arrives as a
  "[completed]" provider-continuation task. This thread's Monitors were stopped when its session
  restarted between turns, so the INTERIM messages are the reliable channel); `t3_thread_send` from this thread in a turn
  woken by a Monitor event (no, 2026-10-26: `parent_not_active`; the inbox line still worked; yes, 2026-12-20 DM2:
  mode `auto` started a new run in the idle sub-orchestrator thread and returned a new `taskId`); a
  sub-orchestrator's `schedule_task` alarm wakes it after a limit reset (yes, 2026-10-26 PB4: fired
  18:22, it resumed and deleted the task); a sub-orchestrator's background-Bash alarm does not (no,
  2026-12-20 DM2: set for 19:01, the thread sat idle until the main thread's `t3_thread_send` at 19:18); a sub-orchestrator's background Bash command survives its own turn end (no, 2026-12-22 DM6: its background `vp run check:changed` output ended `[killed]` a minute after the INTERIM turn end; the template now says to keep the turn alive instead); a child's AskUserQuestion reaching the user (yes, 2026-12-20 DM1: it arrives in this thread as
  "Delegated task … is blocked on a question"; read it with `t3_pending_request` action `read`
  (the threadId and requestId the message names), ask the user from this thread, then answer with
  action `respond`, `answers` keyed by the question's `id`).
- Track worktree (2026-10-30): `t3_worktree_handoff` with `continuationPrompt` resumes the run
  inside the worktree (yes, 2026-11-11 T-M0); a delegated child starts in the parent's worktree (yes, 2026-11-11 T-M0: the T01
  sub-orchestrator printed the track worktree as its `pwd`); `watch_pull_request` wakes on green when the repo has no
  required checks (unknown: branch protection needs a paid plan on a private repo; if it never
  wakes, unwatch and use babysit-pr's `pr-wait --until green` under Monitor).
- Limits: the usage script works (yes, 2026-10-23: printed
  5-hour and 7-day windows); Bash `run_in_background` survives a turn boundary inside the app (yes,
  2026-10-31 PB5: a background `until` loop finished 9 minutes after the turn ended and its
  completion woke the thread).
