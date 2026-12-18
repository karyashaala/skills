---
name: merge-upstream
description: Merge pingdotgg/t3code (`upstream/main`) into the ChatAndCode fork — survey the drift, merge, resolve every conflict hunk by intent, renumber migrations, re-apply the fork's CI/gitmodules fixes, verify on a database snapshot, record the merge.
disable-model-invocation: true
---

# Merge upstream

The fork merges `upstream/main` every one to two weeks. Every merge has bitten the same six places; this skill is the list so no session re-derives it. Source for the hunk discipline: mattpocock/skills `resolving-merge-conflicts` @ c55ee46. Everything else is the fork's own scar tissue (memory notes `upstream-merge-2026-09-04`, `upstream-merge-2026-09-10`, `upstream-merge-2026-12-10`, `fork-ci-runners-and-gitmodules`, `branch-switch-requires-pnpm-reinstall`).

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
4. Most conflicts are rebrand noise. Re-merge each conflicted file with `git merge-file -p --zdiff3 <ours> <fix(base)> <fix(theirs)>`, where `fix` is `fixBrandFiles` from `scripts/brand-audit.ts` (allowlist filtered by path once per file) plus the service-key rule `(["'])t3/<seg>/<rest>\1 → chatandcode/...`. The 2026-10-30 merge went from 1,912 conflicts to 302. Run long jobs with `nohup … &` and a PID file: background shells die when ChatAndCode restarts.
5. On macOS (case-insensitive disk) a case-only upstream rename can vanish from the index. After resolving, compare the index against both parents' trees case-insensitively and restore anything lost.

## Step 3 — resolve every hunk by intent

For each conflicting file, find the primary source for both sides before choosing lines: `git log -S'<distinctive text>' upstream/main -- <file>` and the same on `main`, and read the commit messages / PRs. Then:

- Preserve both intents where they can coexist. Where they cannot, pick the one that matches the merge's goal (upstream is the moving target; the fork's tracks are listed in `plan/INDEX.md`) and note the trade-off in the merge commit body.
- **Do not invent new behavior** in a merge. A fix that neither side had is a follow-up commit, never a conflict resolution.
- **Snapshot trap.** Fork commit `da681fc39` (2026-08-22) copied many upstream files verbatim, so a HEAD-side hunk is often an *older upstream copy*, not fork code. Before keeping HEAD, run `git log -S` against `upstream/main`; if upstream had that exact text and later changed it, take upstream.
- **Migrations: never renumber.** `apps/server/src/persistence/Migrations.ts` is upstream's list exactly; take upstream's side of every hunk there. The fork's own migrations live in `apps/server/src/persistence/ForkMigrations.ts` with their own ledger table `chatandcode_migrations` (decided 2026-10-30, plan/CORRECTIONS.md). If a fork migration ever appears in `Migrations.ts`, move it to `ForkMigrations.ts`. Upstream's `assertV2MigrationsCanRun` refuses to boot when a recorded id has a different name, so a collision is never silent any more.
- **Effect service keys.** Since RN03 the server's keys are `chatandcode/<path>` (derived from the package name by `@effect/tsgo` `deterministicKeys`). Upstream keys arrive as `t3/<path>`; take the fork spelling.
- **Brand text.** Upstream reintroduces `T3 Code`, `t3code`, `@t3tools` on every merge. Resolve the hunk with upstream's *code* and then let `scripts/brand-audit.ts --fix` do the text (RN00 rules), never hand-rename inside the conflict.
- **The brand pass over-renames.** In files new to the fork it rewrites values the fork keeps on purpose: theme ids `t3-code`/`t3-chat`, the MCP icon token `"t3-code"`, the credential owner `"t3"`, relay headers `x-t3-relay-*`, the legacy `t3code/` branch prefix, T3 Chat page ids, store URLs (an App Store id stays T3's), `t3.codes` subdomains with no fork twin (`ingest.chatcode.ca` does not exist), and one half of a test fixture. Review every `dash` and `name-lower` rewrite in production files, restore kept values and allowlist them. The allowlist writes every t3 as `t\u0033`: edit it as text, never re-serialize it.
- **Hermes.** Any new `toSorted` / `toReversed` / `findLast` / `at(-1)` in `apps/mobile` or `packages/client-runtime` crashes the phone at launch while Node tests stay green. `git diff main...upstream/main -- apps/mobile packages/client-runtime | grep -nE 'toSorted|toReversed|findLast|\.at\(-'` and patch to copy+sort.

**Done when:** `git diff --name-only --diff-filter=U` is empty and every kept-HEAD hunk has been checked against the snapshot trap.

## Step 4 — the fork's post-merge fixes (every time)

1. **CI runners.** `grep -rn blacksmith .github/workflows` (`release.yml` passes them as `runner:` inputs) → GitHub's free labels: `ubuntu-24.04`, `ubuntu-24.04-arm`, and the macOS image with upstream's Xcode major (`*-macos-26` → `macos-26`, `*-macos-27` → `xcode-27`). Never an older macOS: `macos-15` has only Xcode 16, and the desktop's Apple Speech helper needs 26. Android and preview-only workflows can keep blacksmith.
2. **Duplicate YAML keys.** `python3 -c "import yaml,sys; yaml.safe_load(open('.github/workflows/ci.yml'))"` is not enough (PyYAML keeps the last key); use `grep -nE '^  [a-z_]+:$' .github/workflows/ci.yml | sort -k2 | uniq -d -f1`. A duplicate job key makes GitHub reject the file and every push shows a 0-second failure.
3. **Gitmodules.** `git ls-files -s | awk '$1=="160000" {print $4}'` vs the `path =` lines in `.gitmodules`. Every gitlink must be mapped with `update = none` or the Cloudflare Workers build (app.chatcode.ca) fails. Add the missing ones.
4. **Reinstall.** `CI=true pnpm install` — `CI=true` is required when the pinned pnpm version changed, and it usually has. A `MISSING_EXPORT` afterwards is a stale install, not a code bug.
5. **Rebrand fix pass.** `node scripts/brand-audit.ts --fix` per RN00's rules on the slices that have shipped; then by hand grep for the four known regex misses: `exec t3`, `'!t3'`, `t3#build`, `\bt3\b` in shell strings.

## Step 5 — verify (targeted, plus one repo-wide typecheck)

1. **Typecheck every package, the way CI does:** `vp run typecheck` from the repo root (about 44 packages). This is the one repo-wide check here, on purpose: the user approved it for merges, despite AGENTS.md's no-repo-wide rule, after five hand-picked typechecks missed a duplicate key in `evals` that broke CI (2026-12-10 merge). The summary line must say `N/N successful`. Anything less: `vp run --last-details` names the failed package. vp stops the other tasks at the first failure, so fix and rerun until every task passes. vp colors the error line, so a plain grep for `error TS` can miss it.
2. **Bundle the phone app** the way the iOS store build bundles the main app. `ci.yml` never bundles it, the EAS workflows that do run only on PRs labeled for mobile deployment, by hand, or after publishing, and typecheck does not check that a required file exists. So without this step a broken `require("….png")` path first fails after publishing (2026-12-10 merge: upstream's new image path named a file the fork had renamed). From `apps/mobile`, with `<scratch>` a new directory outside the worktree: `APP_VARIANT=production NODE_OPTIONS=--max-old-space-size=8192 ./node_modules/.bin/expo export:embed --platform ios --dev false --minify false --bundle-output <scratch>/main.jsbundle --assets-dest <scratch>/assets`. It must print `iOS Bundled … (N modules)`, within a minute or two. It checks the main app's iOS bundle and nothing more: requires in branches chosen at runtime (every `APP_VARIANT` brand image) are resolved, but branches dead at build time (`__DEV__`, `Platform.OS`) and `*.android.ts(x)` files are not, the widget layouts (bundled separately from the `initialLayout` paths in `app.config.ts`) are not checked, and the store build's Hermes bytecode step does not run. Delete `<scratch>` afterwards.
3. `vp test run` on the migration tests and on every test file that conflicted.
4. **Boot on a snapshot, never the live DB.** `node apps/server/scripts/migrate-dev-db.ts --projects 10000 --threads-per-project 100000 --base-dir "$PWD/.chatandcode"` copies the live database read-only, runs the migrations and prints which ran: exactly the new upstream ids, and no fork migration again. Then `node apps/server/src/bin.ts serve --base-dir "$PWD/.chatandcode" --port <free> --host 127.0.0.1 --no-browser`, read the startup log, and stop it by the PID you captured. Read the copy with `sqlite3 "file:<path>?immutable=1"`.
5. Known environmental failures that are NOT the merge's fault: `/var` vs `/private/var` cases (`AgentSessionScanner`, `invocation`, `ServerEnvironment`, `GitVcsDriverCore`, `entrypoint`), Antigravity/Cursor tests on macOS; `connectCliAuth` when `.env.local` holds the fork's CLI OAuth id. The desktop app exports `ELECTRON_RUN_AS_NODE=1` into agent shells: run tests with `env -u ELECTRON_RUN_AS_NODE`. In zsh, `$files` does not word-split; loop over file lists in bash.
6. The pre-commit hook runs `vp fmt`, `vp lint` and knip over the staged set, and new upstream lint rules apply to fork files: run `vp fmt --check`, `vp lint` and `vp run knip:check` on the merge's changed files before committing.

**Done when:** every package typechecks, the phone bundle builds, the touched tests pass, and the snapshot boot ran only the new migrations.

## Step 6 — record and hand back

1. Commit: `merge: upstream/main (<sha>) into main — N commits`, body = what happened to migrations, the decisions per overlap from Step 1, and the trade-offs from Step 3. This is the fork's precedent; keep it. If `main` moved during the merge, merge it into the branch afterwards and port its changes onto upstream's new structure.
2. Update memory: write `upstream-merge-<date>.md` (next free migration id, decisions, follow-ups) and point `MEMORY.md` at it; mark the drift note as merged.
3. Report follow-ups the merge created but does not do: desktop rebuild if Effect/Alchemy/Electron moved; iOS dev client native rebuild if `apps/mobile` native modules changed; fork tickets upstream broke — run `~/.claude/skills/_pipeline/ticket-drift.sh all` and list every ticket with a `MISSING` or `touched` cite; those need `/plan amend` before their `/build`.
4. Do not fast-forward `main` or push. Ask the user, one question, with the recommendation.
