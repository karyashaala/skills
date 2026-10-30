# Mailbox — mid-flight check-ins between the orchestrator and a running worker

Why: the user wants to know what a worker is doing, has done, plans next, and whether it is stuck,
while it runs (2026-10-11, 2026-10-17). Backend A has no send-to-child tool, so two files carry
the conversation. Backend B adds `t3_thread_send` (see workers.md); the files stay as the record.

## Paths — durable, gitignored, inside the worktree

`<worktree>/.scratch/orchestrate/<ID>/` with:
- `progress.md` — the worker writes, the orchestrator reads.
- `inbox.md` — the orchestrator writes, the worker reads.
- `plan.md` — the approved approach (routing.md), when there was one.
- `brief.md` — the review brief; `/multi-review brief <this path>`.
- `orchestrator-progress.md` — a sub-orchestrator's own progress file, same format.
- `report-<role>-<HHMM>.md` — every worker's final message, written before it is sent.
- `partial-<HHMM>.patch` — the dirty tree snapshot taken when a limit or error paused a step.

`.scratch/` is ignored through `.git/info/exclude` (shared by worktrees of this checkout). Never
`/tmp`: it is wiped on reboot, which is how the RF08/RF11 prompt copies and progress files were
lost on 2026-10-12. Reviewer artifacts still go to `/tmp/multi-review-<ID>/` while reviewers run
(multi-review hygiene rule 4), because reviewers can read `.scratch/`.

## Worker obligations — appended to every implementer, planner and verifier prompt

> Progress file: `<path>/progress.md`. Append one line at each of these moments, never rewrite:
> `HH:MM start <role> <model> <effort as reported to you>` before anything else;
> `HH:MM done <phase, ≤ 15 words>` after each Build item, test run, or acceptance item;
> `HH:MM failed <what, ≤ 15 words>` when a command or check fails;
> `HH:MM stuck <why, ≤ 15 words>` before trying a third approach to anything, and before
> stopping under the stop rule;
> `HH:MM note <≤ 15 words>` for anything you touched that the task did not name;
> `HH:MM pid <n> <what>` for every process you start, `HH:MM killed <n>` when you stop it.
> `HH:MM spawned <role> <child thread id>` for every child you spawn (orchestrators only).
> Before your final message, write that same final message to `<path>/report-<role>-<HHMM>.md`:
> if this thread's parent is gone when you finish, the file is the only copy that survives.
> Inbox: `<path>/inbox.md`. Read it before each phase and before any destructive step. A line
> below your last `ack` line is an instruction from the orchestrator: follow it, then append
> `HH:MM ack <inbox line number>` to the progress file. "Report now" means append four lines:
> `working <...>`, `done <...>`, `next <...>`, `stuck <yes/no: ...>`.

Phases are the ticket's Build items (implementer), the plan's steps (planner), or the Acceptance
items (verifier). A worker that never writes `stuck` and still fails is not following the rule;
note it in the LOG line.

## Orchestrator side

1. Create the folder and an empty `inbox.md` before spawning. Put the folder path in the prompt.
2. Arm one Monitor per running worker, timeout 30 min, re-armed on expiry while the worker runs:
   `tail -n0 -F <path>/progress.md | grep --line-buffered -E '^[0-9:]+ (start|done|failed|stuck|note|working|next)'`
   Each matching line arrives as a notification. Between notifications end the turn; never poll
   with awaits.
3. Intervene by appending a numbered, one-or-two-sentence line to `inbox.md` when:
   - a `stuck` line appears (answer the question or redirect; do not wait for the stop report);
   - two `failed` lines name the same phase;
   - a `note` names a file the ticket does not;
   - the plan listed a step the progress lines show the worker skipping or replacing;
   - nothing for 25 minutes on a phase the plan sized as small — first look at
     `git status --short` and the child in the sidebar, then write "Report now".
   The inbox is advisory: the worker reads it at phase boundaries only. For an emergency
   (deleting files, pushing, editing fenced files) stop the child: Backend A → tell the user which
   child to Stop in the sidebar; Backend B → `task_cancel`.
4. Backend B: send the same text with `t3_thread_send` `mode: "steer"` for immediate delivery.
5. Asking for an update costs one inbox line: `N. Report now.` Expect the four lines within the
   worker's next phase. Do not ask more often than once per phase; it is a context cost to the
   worker.
6. After the worker finishes, keep `progress.md`: the LOG line's "corrective runs" and "stuck"
   counts come from it, and a resumed run reads it to see where the previous one got to.

## Sub-orchestrators report the same way

A sub-orchestrator keeps `orchestrator-progress.md` with the same line types, and every turn it
ends (to wait for a child) finishes with a status block the main thread can read without the
file: `STATUS: INTERIM | FINAL · working: … · done: … · next: … · stuck: yes/no …`.
