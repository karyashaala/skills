# Pipeline workers — the ONLY place model names, effort levels, and dispatch mechanics live

Skills refer to workers by ROLE. This file maps each role to a concrete model and says how to
spawn it. Change a model here and every skill follows. Skills never name a model or a version:
they name the role (`implementer-ui`, `reviewer-claude`, …) or at most the vendor (a Claude
seat, a Codex worker).
Which role a ticket gets, and at what effort, is decided by `routing.md` in this folder.

## Roles (lineup set by the user 2026-10-17; review seats changed 2026-10-30: Opus + Astra + Sol + CodeRabbit in rounds, refuters removed; 2026-12-13: Fable 5.2 replaces Opus as the Claude seat, every Astra role on GPT-6.3 Astra; 2026-12-19: plan-critic on GPT-6.1 Terra, since GPT-5.6 Terra left the catalog; 2026-12-22: Gemini 4 Neon joins as a Google review seat)

| Role | instanceId | model | reasoningEffort | Used by |
|---|---|---|---|---|
| implementer-sol | codex | gpt-6.1-sol (fallback gpt-5.6-sol) | routing.md: medium or high | small, mechanical tickets; scoped fixes |
| implementer-astra | codex | gpt-6.3-astra (fallback gpt-6-astra) | routing.md: high or xhigh | server, contracts, client-runtime, hard tickets |
| implementer-ui | claudeAgent | claude-opus-5-5 | high; xhigh when the ticket says `Effort: xhigh` | web and mobile UI tickets |
| planner | the implementer role that will build the ticket | same as that implementer | the approach discussion before hard or wander-prone tickets (routing.md) |
| sub-orchestrator | claudeAgent | claude-opus-5-5 | high | run-track: runs one ticket's /build loop in its own thread |
| verifier | codex / gpt-6.3-astra / high — or claudeAgent / claude-fable-5-2 / high when the acceptance exercises the Claude provider or the app's Claude session, or a Codex verifier already failed the item | | build (exercises acceptance by running the app) |
| reviewer-claude | claudeAgent | claude-fable-5-2 — claude-opus-5-5 when a Fable session wrote the change, so no model reviews its own work | Fable: high, even with `thorough` (its cap); Opus: high, xhigh with `thorough` | multi-review, every round |
| reviewer-astra | codex | gpt-6.3-astra (fallback gpt-6-astra) | high; xhigh with `thorough` | multi-review, every round |
| reviewer-sol | codex | gpt-6.1-sol | high; xhigh with `thorough` | multi-review, every round |
| reviewer-gemini | antigravity | gemini-4-neon (no fallback) | high; xhigh with `thorough` | multi-review, every round |
| reviewer-coderabbit | CLI, not an agent | coderabbit | — | multi-review, round 1 only |
| fixer | routing.md: UI → implementer-ui; server, contracts, client-runtime → implementer-astra; mechanical → implementer-sol | | multi-review steps 4 and 6: fixes, or disagrees with evidence |
| plan-critic | codex | gpt-6.1-terra | medium | plan (reads the plan as the implementer would) |
| snapper | codex | gpt-6.1-sol | medium | build visual step, via the project's own `snap` skill |
| deep-diver | codex | gpt-6.3-astra | high | the repo's `.agents/skills/upstream-watch` skill (UW-D7; track archived 2026-12-05, the skill was never committed). If it ever ships, its own Worker line must mirror this row. |

Codex effort values the pipeline uses: `xhigh`, `high`, `medium`, `low`. The 0.0.47 catalog
also lists `max` / `ultra`; routing.md never asks for them. A Codex
child sometimes self-reports a lower effort than requested (2026-09-06); the spawn echo omits
effort, so record what the child reports in the LOG line.

Model-tier rules:
- Never Sonnet or Haiku. Opus only in the roles above (the user 2026-10-11, generalized 2026-10-17):
  never a server or contracts implementer, never the main track orchestrator unless the user says so.
- Fable 5.2 (the user, 2026-11-11): effort `high` at most, in every role and every skill; never `xhigh` or above.
- Fable is the scarce pool (about half the Claude allowance goes to Fable, Theo Sept 2026). It
  is the Claude review seat in every round (the user, 2026-12-13), verifies when Claude matters,
  and runs the main thread. Never an implementer.
- Gemini 4 Neon (the user, 2026-12-22): the Google review seat only; never an implementer or
  fixer. It runs on the user's Google One AI plan through the Antigravity provider signed in
  with a Google account. Never the Gemini API key sign-in, which bills per use, and never the
  Claude models Antigravity also lists: they use up the plan's AI credits fast.
- Rejected at spawn: `claude-fable-5-2` → `claude-fable-5-1`; `gpt-6.3-astra` → `gpt-6-astra`
  (6.3 needs Codex CLI 0.177.1 or newer); `gpt-6.1-sol` → `gpt-5.6-sol`. Retry once, same
  effort, and say so in the report. `gemini-4-neon` has no fallback: the Google seat is down
  for that run (one reviewer down, said out loud); afterwards read `orchestrator_capabilities`
  for the current Neon id and update the table.
- Usage limits (Claude or Codex): follow `limits.md` in this folder — read the windows before
  spending, pace Claude children, snapshot the tree, pause the step, set the alarm, resume.
  Never swap a Codex model into a Claude role silently; with Fable out, the Claude review seat
  runs on Opus and the report says so (on Opus-written code, as "same model as the author").

**Independence note (updated 2026-12-22):** the reviewers are one Claude seat (Fable, or Opus
for Fable-written code), two OpenAI seats (Astra and Sol), one Google seat (Gemini) and
CodeRabbit: three vendors and four agent seats, plus one outside tool. Astra and Sol share blind
spots, so a finding only the Claude seat or only the Google seat raised deserves the same weight
as one both Codex seats raised. Disagreements are settled in rounds (council-style): the fixer
answers with evidence, the reviewer checks it; there are no refuters. Never drop CodeRabbit or
the Google seat silently; a rate limit is "lower confidence", said out loud.

## Dispatch — two backends; detect the live one at the start of every run

Run ToolSearch for `mcp__chatandcode__delegate_task` (exact tool prefix may differ). Found →
Backend B; not found (a plain terminal session) → Backend C. Say in the first report which
backend is live.

**Backend B — upstream delegated tasks.** Tools in
`apps/server/src/mcp/toolkits/orchestrator/tools.ts`; shapes verified in the running app
2026-10-23:
1. Load once: ToolSearch `select:mcp__chatandcode__delegate_task,mcp__chatandcode__task_status,mcp__chatandcode__t3_thread_send`.
   `orchestrator_capabilities` lists the live catalog; read it when a model id is rejected.
2. Spawn with `delegate_task`: `task` (the skill's text, then the mailbox obligations, then the
   stop rule, verbatim), `title` (`"<ticket> <role> — <model short name>"`), `mode: "async"`,
   `clientRequestId` (`"<ID>-<role>-<n>"`, stable across retries of that spawn, new per round),
   optional `role` (`implementation | review | test | research | design | general`), and
   `target`:
   - Codex: `{ providerInstanceId: "codex", model: "<id>", options: { reasoningEffort: "<effort>" } }`
   - Claude: `{ providerInstanceId: "claudeAgent", model: "<id>", options: { effort: "<effort>" } }`
   - Google: `{ providerInstanceId: "antigravity", model: "<id>", options: { thought_level: "<effort>" } }`
   Omitted fields inherit from this thread (provider, model, runtime mode). Always set `target`.
3. The result returns `taskId` and `childThreadId` and echoes `providerInstanceId` and `model`
   (not effort). Write both ids into STATE.md and state the echo in the final report.
4. Completion arrives as a message "Delegated task <taskId> reached a terminal state"; read the
   child's final message with `task_status` (`summary`). End the turn between spawn and that
   message. `mode: "wait"` + `timeoutMs` blocks this turn (the child keeps running past the
   budget); use it only inside a sub-orchestrator or for jobs under a few minutes.
5. Check-ins: `t3_thread_send` with `threadId: <childThreadId>`, `mode: "steer"` reaches a
   running Codex child mid-turn (verified: result `delivery: "steered"`, the child quoted it).
   Use it for "report now" and corrections; append the same text to the mailbox inbox so the
   record survives. Never use `t3_thread_send` to start a new round; that is a new
   `delegate_task`.
6. Stop a runaway child with `task_cancel` (like a user Stop). Children spawning children works
   (verified: an Opus child spawned a Sol child with `mode: "wait"` and relayed its answer).

**Backend C — no app tools** (plain terminal session). From the repo root, as background
commands: codex roles `codex exec -c model="<model>" -c model_reasoning_effort="<effort>" "<prompt>"`
(retry once without the `-c` flags if the model is rejected); claudeAgent roles via the Agent tool
(`subagent_type: "general-purpose"`, `model: "opus"` or `"fable"` per the role). The Google
seat has no terminal path: it is down under Backend C, and the report says so. CodeRabbit is
always a CLI: `coderabbit review --agent --uncommitted --include-untracked --fresh > /tmp/multi-review-<ID>/coderabbit.txt`
(or, for committed work, `--committed --base-commit <sha>` in place of `--uncommitted --include-untracked`).
Free tier ≈ 3 reviews per hour and a 150-file cap. Split into `--dir` runs only when CodeRabbit
rejects the change as too large (too many files, or over its 100 MiB request limit): each run
writes its own numbered `coderabbit-<n>.txt` in place of `coderabbit.txt`, and every one is read.
`--fresh` (CLI 1.0.0 has it, 0.7.6 does not; `coderabbit update`) reviews the selected changes
from scratch instead of reusing CodeRabbit's last local review. Never pass `--use-credits`, and
never run `coderabbit verify` or `coderabbit code`: they can spend paid credits. Say in the final
report that Backend C was used.

**Independence rule (all backends):** parallel workers never see each other's output. Spawn all
of them first, then collect. Never paste one worker's findings into another worker's prompt.

## Stop rule — appended to every agent worker prompt, after the mailbox obligations

> Stop and report instead of pushing on if: (a) the same check or command fails twice after
> you tried to fix it; (b) finishing would mean changing a file or behavior your task does not
> name; (c) the environment you need (app, server, simulator, login, network) will not come up
> after two attempts; or (d) you are about to do something hard to undo that you were not asked
> to do (delete data, push, force anything). Before you stop, append a `stuck` line to your
> progress file. When you stop, report: what blocked you, what you tried, and the smallest
> change that would unblock it. Then end with the standard report block.

A worker that stops under this rule is working as intended. It is a decision point for the
orchestrator (or the user, per the skill), never a failure to retry blindly. Codex workers in
particular keep trying alternatives when blocked; the rule and the mailbox are what stop that.

## Provider failure — never silently absorbed

- implementer fails entirely (not signed in, provider down, session limit) → STOP that ticket.
  Never implement in the orchestrator instead.
- one reviewer fails → continue; say confidence is lower than usual. A reviewer that fails in a
  later round leaves its own findings to the orchestrator, which decides them from the fixer's
  evidence and a spot-read of the cited lines.
- every agent reviewer fails → STOP. Never fix or commit with zero reviews.
