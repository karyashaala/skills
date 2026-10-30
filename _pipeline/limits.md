# Session limits — prevent, detect, pause, wake, resume

Facts (verified 2026-10-17 in the app's code):
- Neither the app you run today (old `main`) nor `v2` resumes a turn that hit a Claude usage
  limit. The turn ends failed with "Claude usage limit reached. Send the message again once the
  limit resets." A child ends `error`; the orchestrator's own turn just ends. `v2` additionally
  records `failure.class = "usage_limit"` with `resetAt` on the failed turn.
- Partial edits stay in the working tree. Nothing is lost unless something discards them.
- Codex has its own usage limits (ChatGPT 5-hour and weekly windows). `v2` tracks them
  (`account/rateLimits`); the old app does not, so a Codex child's error text is all there is.
- Claude Code's own cron and background-task tools are session-only; whether they survive a
  turn boundary inside the app is unverified. Do not rely on them for a wake-up.

## 1. Prevent — read the limits before spending (when the script can)

`~/.claude/skills/_pipeline/claude-limits.sh` prints each Claude window's utilization percent
and local reset time as one JSON line. It needs a token: first `~/.claude/limits-token` (a
long-lived token from `claude setup-token`, file mode 600, created by the user), then the
`CLAUDE_CODE_OAUTH_TOKEN` variable, then the CLI keychain. It works since 2026-10-23; when it
prints a one-line reason instead, the orchestrator runs blind and section 2's pacing rules
apply either way.

Blind fallback (found 2026-10-18): the app logs every Claude turn's `rate_limit_event` to
`~/.chatandcode/userdata/logs/provider/events.<threadId>.log`. The orchestrator's own thread
id is in any `subthread_await` error ("calling thread '<id>'"). Read the newest
`"unifiedWindows":{...}` there for `five_hour` / `seven_day` utilization and `resetsAt` (epoch
seconds, `date -r <n>`). A dead Claude child's log carries its `errorMessage` and reset time too.

Run it at Step 0 of a run, before every Claude spawn, and after every Claude child report.
Write the result into STATE.md (`limits:` line). Thresholds:
- 5-hour window ≥ 80 % → start no new Claude child; set the alarm (section 4) for that reset;
  Codex-only steps continue (implementers, Astra reviewer, CodeRabbit, Codex verifier).
- 7-day window ≥ 90 % → Claude roles paused until the weekly reset; tell the user the reset time;
  Codex work continues; every Fable or Opus step is queued in STATE.md as `pending Claude`.
- The model-scoped window for Fable ≥ 90 % → Fable roles move to Opus (the Claude review seat on
  Opus-written code, stated as "same model as the author"); the main thread finishes its current
  step and pauses.

## 2. Pace — rules that hold even without the script

- At most two Claude children running at once. A sub-orchestrator counts only while it is
  mid-turn. Never an Opus implementer in parallel with a Claude review seat.
- Codex before Claude inside a ticket: implementer and verifier (Codex) first, then the
  reviewers together, so a limit hit lands on a committed or at least verified tree. Each review
  round spends one Claude child (the Claude seat); count it.
- One UI ticket at a time. The 2026-10-11 hit came from two Opus implementers plus a Fable
  verifier in the same hour.

## 3. Detect

- Claude child: report or status `error` with text matching
  `usage limit|limit reached|rate limit|429|resets|repeated API errors`, or a child that ends
  `error` within a minute of spawning. Get the reset time from the script when it works,
  otherwise from the message, otherwise assume the next 5-hour reset ≤ 5 h away.
- Codex child: same patterns plus `quota|too many requests|try again`. No reset time → wait
  60 minutes, then retry that one child once; a second hit pauses Codex roles until the user says.
- The orchestrator itself: it cannot see its own death. Mitigation is section 5: STATE.md is
  rewritten before every spawn and after every report, and reports also live on disk.

## 4. Pause and wake

On a limit hit, in this order:
1. `git diff > .scratch/orchestrate/<ID>/partial-<HHMM>.patch` if the tree is dirty. Never
   stash, reset or discard; the next worker continues from the tree.
2. STATE.md: the affected step → `paused (claude|codex limit, resets <local time>)`, the
   children still running listed, `limits:` line refreshed.
2b. A dead verifier leaves its sandbox running (2026-10-17: three hours). Kill every PID its
   `progress.md` names in a `pid` line without a matching `killed` line, by PID only, and
   confirm the ports are free before anything else starts a sandbox.
3. Continue every step that needs only the other provider. The Claude seat paused by a Claude
   limit → finish the rounds with Astra, Sol and CodeRabbit, commit, keep the ticket
   `in progress`, record `pending Claude review` in STATE.md; the ticket closes only after the
   Claude seat reviewed the committed range: its round-1 prompt alone, with `git show <sha>` in
   place of `git status` and `git diff`; a real finding is fixed by the fixer as a new commit. Both Codex seats paused by a Codex limit → the same,
   the other way round.
4. Set the alarm when the reset is within 6 hours; beyond that, tell the user the reset time and
   stop the run cleanly.
   - Backend A (old app only): spawn an **alarm** child, Codex / `gpt-6.1-sol` / low, title
     `"alarm — <ID> limit resets <HH:MM>"`, prompt:
     > You are an alarm clock, nothing else. Do not read or change any file. Loop: run
     > `sleep 240` (if your shell tool takes a timeout, pass 300000 ms; if a sleep is cut
     > short, just sleep again), then run `date +%H:%M`. When the local time is at or past
     > <HH:MM>, reply with exactly: `ALARM <ID>: limit window should have reset at <HH:MM>` and
     > stop. Never reply before that time.
     Its report wakes this thread through the app's delivery of child reports. The woken turn
     re-runs the limits script (or just retries the paused step once) and continues.
   - Backend B (live since 2026-10-22): `schedule_task` with `{type:"fixed_time", timeOfDay:"<HH:MM>"}`,
     `bindToCurrentThread: true`, prompt `/run-track resume`; delete the task in the resumed
     turn with `delete_scheduled_task`. No agent sleeps.
5. End the turn with one line for the user: what is paused, until when, what keeps running.

## 5. Resume — `/run-track resume`, by the alarm or by the user

1. Read STATE.md, then run the limits script; if a window is still above threshold, re-arm
   the alarm and stop.
2. For every child listed in STATE.md: `subthread_await` with a 60-second timeout. The app
   reads the child's latest turn as its report, so a child that finished while this thread was
   down returns its report now; `running` means it is still working; `error` text goes through
   section 3.
3. For children of a dead sub-orchestrator (they cannot be awaited from here): read
   `.scratch/orchestrate/<ID>/report-*.md`, which every worker writes before its final message
   (mailbox.md). Spawn a new sub-orchestrator with "Resumed run: read progress.md, the report
   files and `git status --short`; keep what is right; continue from the first unfinished
   step."
4. For a dead implementer: same resumed-run preamble; the partial patch stays as a record.
5. Re-arm the Monitors, refresh STATE.md, continue the loop.

## 6. What the user can do once

Create `~/.claude/limits-token` with a token from `claude setup-token` (mode 600) so section 1
stops running blind. Nothing else in this file needs a human.
