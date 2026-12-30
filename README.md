# project_manager_agent

**Repository `project_manager_agent` · command `pm`**

Project state that lives in your repo and updates itself when you commit.

![version](https://img.shields.io/badge/version-0.1.0-blue)
![license](https://img.shields.io/badge/license-MIT-green)
![python](https://img.shields.io/badge/python-3.8%2B-yellow)
![dependencies](https://img.shields.io/badge/dependencies-none-success)

Most projects have three places that claim to describe them: the README (stale), the issue
tracker (disconnected from the code), and the head of whoever last touched it (unavailable).
AI agents make this worse: every session re-explores the repository because there is no
single place that answers *where are we, what works, what is next*.

`pm` is a small command-line tool that keeps that answer in `.pm/` as plain JSON, prints it
when work starts, and rewrites it when work lands — in the same commit as the code.

---

## The problem

- **Documentation rots because nothing forces it to be updated.** If updating docs is a
  separate step, it loses to shipping.
- **Status lives outside the code.** A ticket says "in review" long after the branch merged;
  nothing ties the claim to a commit.
- **Agents start blind.** Without a compact, current state, an agent either re-reads half the
  repository or confidently invents where things stand.

`pm` does not ask anyone to be disciplined. It makes reading and writing part of the git
boundaries you already have.

## How it works

```mermaid
flowchart LR
    A["git-begin<br/>creates worktree + task"] -->|prints project_state| B["you / your agent"]
    B -->|code changes| C["git-finish"]
    C -->|pm update: facts + model prose| D[(".pm/*.json")]
    C -->|pm compress<br/>only over threshold| D
    D -->|committed with the code| D
    D -->|injected at the next begin| A
```

Two boundaries, two guarantees:

| Boundary | Guarantee |
|---|---|
| `git-begin` | the current state is **printed**, so whoever starts work cannot miss it |
| `git-finish` | the state is **rewritten before the commit**, so it can never lag behind the code |

There is no daemon, no database, no OpenCode/Claude plugin, no server. Just git hooks you
invoke explicitly and JSON you can read.

## What gets stored

Everything lives under `.pm/`, all plain JSON:

| File | Role |
|---|---|
| `project.json` | what the project is, who it is for, stack, entrypoints, how to run |
| `state.json` | generated summary: phase, progress, current task, next up — never edited by hand |
| `structure.json` | layered directory map: what each folder contains |
| `roles.json` | description cache keyed by path, so only changed folders are re-described |
| `milestones.json` | milestones — the only source of the progress percentage |
| `features.json` | feature ledger, promoted from finished tasks |
| `tasks/feat-push.json` | one file per task, named after its branch: the smallest possible merge surface |
| `log/2026-12.jsonl` | append-only journal; compressed text is archived here, never lost |

`project.json`:

```json
{
  "name": "Job Runner",
  "intro": "A small job runner exposing an HTTP health endpoint; executes queued jobs with retries for the internal data team.",
  "audience": "internal data team",
  "stack": ["Python", "HTTP"],
  "entrypoints": [{ "name": "HTTP service", "cmd": "", "file": "src/api/server.py" }],
  "how_to": { "dev": "", "test": "", "deploy": "bash scripts/deploy.sh" }
}
```

`state.json` is a **product**, not a document: `pm repair` rebuilds it from tasks, features and
milestones. That is why it never becomes a merge conflict you have to think about.

## The directory map

`find .` is not documentation. `pm tree` describes folders at the level a person needs — and
prints individual files only where they carry the core logic:

```text
Languages: python 43% · docs 29% · 6 files
  README.md
  ★ requirements.txt
├─ scripts/  deployment scripts  (1)
  │  ★ deploy.sh  [3 lines]
├─ src/  application source  (3)
  ├─ api/  HTTP API  (1)
    │  ★ server.py  [11 lines]
  ├─ core/  core job pipeline  (2)
    │  ★ queue.py  [7 lines]
    │  ★ scheduler.py  [11 lines]
```

Rules, in order of importance:

- a folder is **always** described by one sentence about what it holds;
- a folder with ≤ 12 files lists them all;
- a larger folder lists the files that carry core logic — **all of them** when the whole
  folder is core, because core code clusters instead of spreading evenly;
- everything else collapses into one line such as `…32 more: 31 py, 1 json`.

There is no scoring formula. An entrypoint, a file others import, a file whose whole job is to
be the entry, and a file the model recognises as central are all just "core". The model writes
the wording; the layout rules keep it stable.

## Quick start

```bash
git clone <your-fork-url> project_manager_agent
cd project_manager_agent
make install            # symlinks pm, git-begin, git-finish into ~/.local/bin

cd /path/to/your/project
pm init                 # git init if needed, .pm/ baseline, .env template, README pointer,
                        # plus a codegraph index when codegraph is installed
pm show                 # what this project is, right now
pm tree                 # where everything lives
```

`pm init` works on three kinds of directories:

- **empty** — scaffolding plus a "baseline pending" flag, and `pm init --purpose "…"` to fill it;
- **existing code** — one baseline scan (`git ls-files`, manifests, recent churn, README) that
  produces `project.json`, `structure.json` and low-confidence initial features;
- **already initialised** — idempotent: it only fills what is missing.

## The daily loop

```bash
git-begin "add retry metrics" --branch feat/metrics
#   → git fetch latest, base synced to upstream, worktree created,
#     task opened for feat/metrics, project_state printed
#     (fetch failure only warns, never blocks; add --no-fetch to skip)

# …work…

git-finish "feat: add retry metrics" --merge --delete --push
#   1. pm update    facts + model prose, from the real diff
#   2. pm task close
#   3. commit       state and code in one commit
#   4. pm compress  only if a description passed the threshold — separate commit
#   5. merge, clean up, push — worktree, local branch and the remote branch
```

Leftover remote branches are the one thing a forgotten cleanup leaves behind. Sweep them
with the same tool (safe by default: only branches already merged into `origin/<base>`):

```bash
git-finish --prune-remote --dry-run   # list what would go
git-finish --prune-remote             # delete merged remote branches, keep the rest
```

`git-begin` prints this at the start of every task:

```xml
<project_state source=".pm" phase="v0.3" progress="67%" updated="…">
Job Runner · milestones 12/18
about: A small job runner exposing an HTTP health endpoint…
current: Feishu push [doing] (branch feat/feishu); blocked: tenant id
next: Memory leak · Packaging
features 9 live / 2 wip · tasks 3 open / 24 done
layout: scripts/ · src/ · tests/
⚠ 3 commits since last sync; git-finish will fold them in
</project_state>
```

## Commands

| Command | What it does |
|---|---|
| `pm init [dir]` | scaffold `.pm/`, `.env`, `.gitignore`; baseline scan |
| `pm show [--brief] [--full] [--json]` | current state, for a person or an agent |
| `pm tree [--depth N] [--path P]` | layered directory map |
| `pm task open --title … --branch …` | open a task (called by `git-begin`) |
| `pm task close [--branch …]` | close a task (called by `git-finish`) |
| `pm task list` | tasks, priority order (the branch is the task key) |
| `pm update [--since REF] [--note …]` | refresh structure + semantic state |
| `pm compress [--threshold N]` | compress over-long task descriptions |
| `pm repair` | rebuild `state.json` / `structure.json` after a merge conflict |
| `pm milestone list / add / done <title>` | milestones — the only source of the progress percentage |
| `pm rollback` | restore `.pm/` to the version in HEAD |
| `pm doctor` | self-check: key, gitignore, sync lag, README block, remote |

## Where the text comes from

Three layers, cheapest first:

| Layer | Source | Cost |
|---|---|---|
| mechanical | git: branch→task binding, status, changed files, directory hashes, entrypoints | zero |
| statistical | progress from milestones, counts from tasks and features | zero |
| prose | one model call per finish, using the real diff | one small call |

The mechanical layer alone is useful. The model only writes sentences a human would otherwise
have to write by hand, and it is always non-blocking:

- no API key → `pm update` still records files and structure, `pm compress` is skipped;
- bad JSON or a timeout → retry once, then fall back with a warning;
- the commit always succeeds.

Model settings come from the project `.env` (gitignored, and read from the primary checkout
when you are inside a linked worktree):

```dotenv
PM_MODEL=gpt-4o-mini
PM_API_BASE=https://api.openai.com/v1
PM_API_KEY=
PM_API_KEY_FROM=
PM_LANG=en
PM_DESC_THRESHOLD=2000
PM_UPDATE=on
```

`PM_API_KEY_FROM=OPENAI_API_KEY` (or any env var name) keeps the secret out of the file
entirely. `PM_UPDATE=off` disables the model layer for a repo.

## Design decisions

- **JSON only.** No generated Markdown to drift from the source of truth. `pm tree` and
  `pm show` render on demand; the JSON *is* the document.
- **One task per file, keyed by branch.** Branches are worktrees; a single `tasks.json` would
  conflict on every merge. `state.json` is generated for the same reason. There are no task
  numbers: a task file is named after its branch (`feat/push` → `feat-push.json`), so parallel
  worktrees can never hand out the same identifier. Milestones are keyed by title and features
  by name.
- **Commit-time, not session-time.** Sessions end without a reliable final hook. Commits do not.
- **Compression is a separate commit.** `chore(pm): compress …` can be reverted without
  touching the feature.
- **READMEs are never rewritten.** `pm init` inserts a two-line pointer block after the first
  heading, using markers, and every original line stays byte-identical and in order.
- **No hooks installed behind your back.** No `post-commit`, no `post-merge`; a half-finished
  state on the base branch is worse than a warning.
- **Secrets are redacted before the model sees them.** `pm update` strips API keys, tokens,
  passwords and private keys from the diff, and `pm update --dry-run` prints exactly what
  would be sent — nothing leaves the machine until you have seen it.

## Non-goals

- Not an issue tracker. No assignees, comments, or web UI.
- Not a time tracker, Gantt chart, or sprint tool.
- Not a knowledge base. Long-form design notes belong in `log/` entries or your own docs.
- It does not police you. Manual commits are not intercepted; `git-begin` reports the drift
  and the next `git-finish` folds it in.

## Install / uninstall

```bash
make install     # symlink into ~/.local/bin, backing up any existing file
make uninstall   # remove the symlinks; .bak-* backups are kept
make test        # end-to-end test under /tmp/opencode, never your repos
```

Because installation is a symlink, editing this checkout upgrades the installed command. There
is no version to bump and no copy to forget.

## Status

<!-- pm:begin -->
> **Project state** — progress, feature ledger and the layered map live in `.pm/` (managed by pm). Quick look: `pm show` · structure: `pm tree`
<!-- pm:end -->

## License

MIT. See [LICENSE](LICENSE).
