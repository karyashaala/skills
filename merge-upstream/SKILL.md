---
name: merge-upstream
description: Merge pingdotgg/t3code (`upstream/main`) into the ChatAndCode fork — survey the drift, merge, resolve every conflict hunk by intent, renumber migrations, re-apply the fork's CI/gitmodules fixes, verify on a database snapshot, record the merge.
disable-model-invocation: true
---

# Merge upstream

The fork merges `upstream/main` every one to two weeks. Every merge has bitten the same six places; this skill is the list so no session re-derives it. Source for the hunk discipline: mattpocock/skills `resolving-merge-conflicts` @ c55ee46. Everything else is the fork's own scar tissue (memory notes `upstream-merge-2026-09-04`, `upstream-merge-2026-09-10`, `fork-ci-runners-and-gitmodules`, `branch-switch-requires-pnpm-reinstall`).

Read `../grilling/BEGINNER-MODE.md` before asking the user anything: one decision per message, plain English, a recommendation.

## Step 1 — survey the drift before touching anything

1. `git fetch upstream` then `git log --oneline main..upstream/main | wc -l` and `git log --oneline upstream/main..main | wc -l` — say how far apart the two sides are.
2. List what upstream did in the areas the fork owns: `gh pr list --repo pingdotgg/t3code --state merged --search "merged:>=<date of last merge>" --limit 200 --json number,title,mergedAt`. Group by the fork's tracks (chat mode, subthreads, rebrand, mobile home, relay, usage) and flag every overlap. Memory note `upstream-drift-2026-09-09` is the shape of this summary.
3. Check for new upstream migrations: `git diff --stat main...upstream/main -- apps/server/src/persistence/Migrations/`. Note the fork's highest id (`ls apps/server/src/persistence/Migrations/ | tail -1`).
4. Present the survey in plain English and ask ONE question: merge everything, or exclude something? Precedent: the fork always takes everything ("merge: upstream/main (<sha>) into main — N commits").

**Done when:** the user has approved the scope and you have written down the last-merge sha, the count, the fork's next free migration id, and the overlap list.

## Step 2 — merge on a branch

1. `git status` clean, on `main` (or the branch the user names). `CI=true pnpm install` is NOT needed yet.
2. `git switch -c merge/upstream-<YYYY-MM-DD>` then `git merge upstream/main`. Expect conflicts; do not `--abort`.
3. `git diff --name-only --diff-filter=U | wc -l` — say how many files conflict.

## Step 3 — resolve every hunk by intent

For each conflicting file, find the primary source for both sides before choosing lines: `git log -S'<distinctive text>' upstream/main -- <file>` and the same on `main`, and read the commit messages / PRs. Then:

- Preserve both intents where they can coexist. Where they cannot, pick the one that matches the merge's goal (upstream is the moving target; the fork's tracks are listed in `plan/INDEX.md`) and note the trade-off in the merge commit body.
- **Do not invent new behavior** in a merge. A fix that neither side had is a follow-up commit, never a conflict resolution.
- **Snapshot trap.** Fork commit `da681fc39` (2026-08-22) copied many upstream files verbatim, so a HEAD-side hunk is often an *older upstream copy*, not fork code. Before keeping HEAD, run `git log -S` against `upstream/main`; if upstream had that exact text and later changed it, take upstream.
- **Migrations are renumbered, never merged at upstream's id.** The Effect Migrator silently skips an id it has already applied, so a duplicate id means a migration that never runs on the live database. New upstream migrations get the fork's next free ids, in upstream's order; their tests' `toMigrationInclusive` ids shift the same way. Record the mapping ("upstream 060–062 → fork 060–062" or whatever it is) for the commit body.
- **Effect service keys.** Since RN03 the server's keys are `chatandcode/<path>` (derived from the package name by `@effect/tsgo` `deterministicKeys`). Upstream keys arrive as `t3/<path>`; take the fork spelling.
- **Brand text.** Upstream reintroduces `T3 Code`, `t3code`, `@t3tools` on every merge. Resolve the hunk with upstream's *code* and then let `scripts/brand-audit.ts --fix` do the text (RN00 rules), never hand-rename inside the conflict.
- **Hermes.** Any new `toSorted` / `toReversed` / `findLast` / `at(-1)` in `apps/mobile` or `packages/client-runtime` crashes the phone at launch while Node tests stay green. `git diff main...upstream/main -- apps/mobile packages/client-runtime | grep -nE 'toSorted|toReversed|findLast|\.at\(-'` and patch to copy+sort.

**Done when:** `git diff --name-only --diff-filter=U` is empty and every kept-HEAD hunk has been checked against the snapshot trap.

## Step 4 — the fork's post-merge fixes (every time)

1. **CI runners.** `grep -n blacksmith .github/workflows/ci.yml` → replace with `ubuntu-24.04` / `macos-15`. Other workflows keep blacksmith (unused by the fork).
2. **Duplicate YAML keys.** `python3 -c "import yaml,sys; yaml.safe_load(open('.github/workflows/ci.yml'))"` is not enough (PyYAML keeps the last key); use `grep -nE '^  [a-z_]+:$' .github/workflows/ci.yml | sort -k2 | uniq -d -f1`. A duplicate job key makes GitHub reject the file and every push shows a 0-second failure.
3. **Gitmodules.** `git ls-files -s | awk '$1=="160000" {print $4}'` vs the `path =` lines in `.gitmodules`. Every gitlink must be mapped with `update = none` or the Cloudflare Workers build (app.chatcode.ca) fails. Add the missing ones.
4. **Reinstall.** `CI=true pnpm install` — `CI=true` is required when the pinned pnpm version changed, and it usually has. A `MISSING_EXPORT` afterwards is a stale install, not a code bug.
5. **Rebrand fix pass.** `node scripts/brand-audit.ts --fix` per RN00's rules on the slices that have shipped; then by hand grep for the four known regex misses: `exec t3`, `'!t3'`, `t3#build`, `\bt3\b` in shell strings.

## Step 5 — verify (targeted, never repo-wide)

1. Five scoped typechecks, one per package: `vp run --filter <name> typecheck` for the server (`chatandcode`), web, mobile, client-runtime and contracts. Read each `name` from its `package.json` at the time — the scope is mid-rename (`@t3tools/*` today, `@cctools/*` after RN16).
2. `vp test run` on the migration tests and on every test file that conflicted.
3. **Boot on a snapshot, never the live DB.** `mkdir -p .chatandcode/userdata && rm -f .chatandcode/userdata/state.sqlite*` then the `VACUUM INTO` one-liner from AGENTS.md "Test data"; `node apps/server/src/bin.ts serve --home-dir "$PWD/.chatandcode"` and read the migration log: it must run exactly the new ids and nothing lower, and the thread count must match. Stop the server by the PID you captured.
4. Known environmental failures that are NOT the merge's fault: `/var` vs `/private/var` symlink cases in `AgentSessionScanner`, `entrypoint`, Antigravity/Cursor tests on macOS; `connectCliAuth` when `.env.local` holds the fork's CLI OAuth id.

**Done when:** the five typechecks are clean, the touched tests pass, and the snapshot boot ran only the new migrations.

## Step 6 — record and hand back

1. Commit: `merge: upstream/main (<sha>) into main — N commits`, body = the migration mapping, the decisions per overlap from Step 1, and the trade-offs from Step 3. This is the fork's precedent; keep it.
2. Update memory: write `upstream-merge-<date>.md` (next free migration id, decisions, follow-ups) and point `MEMORY.md` at it; mark the drift note as merged.
3. Report follow-ups the merge created but does not do: desktop rebuild if Effect/Alchemy/Electron moved; iOS dev client native rebuild if `apps/mobile` native modules changed; fork tickets upstream broke — run `~/.claude/skills/_pipeline/ticket-drift.sh all` and list every ticket with a `MISSING` or `touched` cite; those need `/plan amend` before their `/build`.
4. Do not fast-forward `main` or push. Ask the user, one question, with the recommendation.
