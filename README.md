# skills

The Claude Code skills from `~/.claude/skills`, kept in git so every machine has the same set.

## Set up a new machine

If `~/.claude/skills` does not exist yet:

```bash
git clone https://github.com/karyashaala/skills.git ~/.claude/skills
```

If it already exists (the Claude app creates it to hold `synced/`), turn it into a clone in place:

```bash
cd ~/.claude/skills
git init -b main
git remote add origin https://github.com/karyashaala/skills.git
git fetch origin
git checkout -t origin/main
```

## Keep machines in step

After changing a skill:

```bash
cd ~/.claude/skills && git add -A && git commit -m "<what changed>" && git push
```

On the other machine: `cd ~/.claude/skills && git pull`.

`synced/` and `.trash/` are not in the repo. The Claude app manages them and syncs them from the claude.ai account by itself.

## What's here

| Skills | Source |
| --- | --- |
| `_pipeline` (shared files), `shape`, `architect`, `plan`, `build`, `multi-review`, `run-track`, `merge-upstream`, `explainer`, `ui-build` (deprecated) | written here |
| `babysit-pr`, `file-pr`, `full-send`, `full-stop`, `leaving-pr-comments`, `modernize`, `sol-loop`, `takeover` | [t3dotgg/tstack](https://github.com/t3dotgg/tstack), MIT, see `licenses/tstack-MIT.txt` |
| `diagnosing-bugs`, `domain-modeling`, `grill-with-docs`, `grilling` | [mattpocock/skills](https://github.com/mattpocock/skills), MIT, see `licenses/mattpocock-skills-MIT.txt`, with local edits |

Each third-party skill has an `INSTALLED-FROM.txt` naming the upstream commit and any local changes.

Some skills expect things outside this folder: settings in `~/.claude/CLAUDE.md`, the ChatAndCode MCP tools (`delegate_task`, `watch_pull_request`), `gh`, and `python3` for `babysit-pr/scripts/pr-wait`.
