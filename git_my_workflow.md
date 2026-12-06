# Git — My Workflow

How **my** repos actually work, and the routine for each actor.
General commands: [git_github_cheat_sheet.md](./git_github_cheat_sheet.md) · Something went wrong: [git_scenarios.md](./git_scenarios.md)

---

## 0. Mental model (read once, saves hours)

```
 working tree ──git add──▶ staging (index) ──git commit──▶ local repo ──git push──▶ origin (GitHub)
      ▲                                                        │  ▲                      │
      └──────────────── git switch / git restore ──────────────┘  └──── git fetch ───────┘
```

- A **commit** is a full snapshot + a pointer to its parent(s). Commits never change; "editing" one makes a new one.
- A **branch** is just a movable label on a commit. Creating one is free; deleting one deletes no commits.
- `HEAD` = "where I am now" (usually a branch).
- `origin/main` = **my last-known copy** of GitHub's `main`. It only updates on `git fetch` / `git pull`.
  `git status` saying "up to date with origin/main" means up to date with *that copy*, not with GitHub right now.
- `git pull` = `git fetch` + `git merge`. Fetch is always safe; merge is what can conflict.

---

## 1. Who touches my repos

| Actor | Branches it creates | What I do |
|-------|---------------------|-----------|
| **Me** | `feature/<thing>`, `fix/<thing>` | §3 daily loop |
| **Claude Code** (cloud sessions) | `claude/<random-name>` | §4 review & merge |
| **Copilot agent** | `copilot/<thing>` | same as Claude |
| **Dependabot** | `dependabot/<ecosystem>/...` (Mondays) | §5 weekly routine |
| **Production server** | none, only `git pull` | §6 |

---

## 2. What my repos look like today → what to change

| Observed | Problem | Fix |
|----------|---------|-----|
| yawmia: commits straight to `main` | no CI before it's on `main`; `main` = what the server deploys | branch + PR, even solo (§3) |
| quiz_craft: `feature → development → main` | 2 merges per change, `development` drifts from `main` | drop `development` until a staging server exists ([GitHub flow](https://docs.github.com/en/get-started/using-github/github-flow)) |
| 11 old branches on GitHub | noise, confusion over what's live | `gh repo edit --delete-branch-on-merge` (once per repo) |
| 6–9 open Dependabot PRs, many superseded | updates never land, security fixes included | §5, weekly |
| No branch protection (private repo, free plan) | GitHub won't *stop* me merging a red PR | **rule: never merge red.** Check `gh pr checks` first |
| quiz_craft: `feat(x): …`, yawmia: plain sentences | inconsistent history | pick one: Conventional Commits (§7) |

---

## 3. Daily loop (my own work)

```bash
git switch main && git pull                      # 1. start from fresh main
git switch -c feature/question-import            # 2. one branch per change

# … work … (commit small, often)
git status                                       # 3. what changed?
git diff                                         #    read it before staging
git add -p                                       #    stage hunk by hunk (catches debug prints)
git commit -m "feat(questions): import from Excel"

git push -u origin HEAD                          # 4. first push (-u = remember the remote branch)
gh pr create --fill                              # 5. PR, title/body from commits
gh pr checks --watch                             # 6. wait for CI

gh pr merge --squash --delete-branch             # 7. merge (green only!)
git switch main && git pull                      # 8. sync, then back to 1
```

Main moved while I was working?

```bash
git fetch origin
git merge origin/main          # bring main into my branch (safe: no history rewrite)
```

---

## 4. Reviewing a Claude / Copilot branch

```bash
gh pr list                                       # find the PR number
gh pr checkout 151                               # fetch + switch to its branch
#   (no PR yet? → git fetch origin && git switch claude/funny-goldberg-x53r2u)

git log --oneline main..HEAD                     # commits it adds
git diff main...HEAD --stat                      # files it changed (3 dots = since it branched)
git diff main...HEAD -- path/to/file.py          # one file in detail

just up && just manage migrate                   # try it for real
gh pr checks                                     # CI green?
gh pr merge 151 --merge --delete-branch          # merge
git switch main && git pull
```

⚠️ If the branch has **migrations**, roll them back before switching away (see [scenarios §10](./git_scenarios.md#10-switched-branch-and-the-database-is-wrong)).

**Merge method**
- `--squash`: whole PR → 1 commit on `main`. Default for my own small PRs and Dependabot.
- `--merge`: keeps every commit + a merge commit. Use when the branch's commits tell a story (Claude's multi-step branches).
- Avoid `--rebase` on GitHub: it rewrites commit hashes, so my local branch no longer matches.

---

## 5. Dependabot — weekly (Monday)

```bash
gh pr list --author "app/dependabot"             # what's waiting
gh pr checks <n>                                 # green?
gh pr merge <n> --squash --delete-branch         # merge one
```

| Situation | Action |
|-----------|--------|
| Several PRs bump the same thing (traefik 3.7.16, 3.7.19, 3.8.0) | merge the newest; Dependabot closes the older ones itself |
| PR is out of date / has conflicts | comment `@dependabot rebase` on it |
| PR is broken beyond rebase | comment `@dependabot recreate` |
| A **major** bump (postgres 18 → 19, python 3.13 → 3.15) | don't merge blindly: test locally (`gh pr checkout <n>`, `just build`, `just up`). Postgres major = data migration |
| Never want this update | `@dependabot ignore this major version` |

---

## 6. The production server

The server only **reads**: `git pull` → `docker compose pull` → `up -d`.

```bash
git config pull.ff only        # once, on the server: refuse anything but a clean fast-forward
```

- Never edit a tracked file on the server. Server-only values go in **gitignored** files (`.env`, `.envs/.production/`).
- If `git pull` refuses → [scenarios §18](./git_scenarios.md#18-git-pull-on-the-server-refuses).

---

## 7. Commit messages (Conventional Commits)

```
<type>(<scope>): <what, in the imperative>

<optional body: WHY, not what. The diff already says what.>
```

| type | when |
|------|------|
| `feat` | new behaviour for users |
| `fix` | bug fix |
| `refactor` | same behaviour, different code |
| `test` / `docs` | tests only / docs only |
| `chore` | deps, config, tooling (Dependabot uses `chore(deps)`) |
| `ci` | GitHub Actions |
| `i18n` | translations (my addition, already used in quiz_craft) |

Scope = the Django app: `feat(quizzes): …`, `fix(classrooms): …`.

---

## 8. Global config I want (once per machine)

```bash
git config --global init.defaultBranch main
git config --global pull.rebase false          # pull = merge (predictable)
git config --global fetch.prune true           # drop origin/<branch> once deleted on GitHub
git config --global push.autoSetupRemote true  # first `git push` works without -u
git config --global rerere.enabled true        # remember how I resolved a conflict
git config --global diff.algorithm histogram   # more readable diffs
git config --global core.editor "code --wait" # or nano
git config --global --edit                     # then paste the aliases below
```

```ini
[alias]
    lg = log --oneline --graph --decorate --all
    # local branches whose GitHub branch was deleted (merged PRs)
    gone = "!git for-each-ref --format='%(refname:short) %(upstream:track)' refs/heads | awk '$2 == \"[gone]\" {print $1}'"
```

(Aliases go in the file, not via `git config alias.x "!…"`: bash treats `!` inside double quotes as history expansion.)
