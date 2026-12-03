# Git — Scenarios Playbook

"I'm in situation X, what do I type?" Cases from my own stack (Django + uv + Docker + GitHub + agents).
Routine: [git_my_workflow.md](./git_my_workflow.md) · Commands: [git_github_cheat_sheet.md](./git_github_cheat_sheet.md)

> **Golden rules**
> 1. Before anything scary: `git status`, and **read it**. It usually tells you the command to run.
> 2. Not pushed yet → rewrite freely (`amend`, `reset`). Already pushed → add a new commit (`revert`), don't rewrite.
> 3. Panic button: `git reflog`. Committed work is almost never lost (§15).
> 4. Never `--force` on `main`. On my own branch, only `--force-with-lease`.

---

## Commits

### 1. Committed on `main`, meant to be on a branch
**Not pushed:**
```bash
git switch -c feature/x          # new branch keeps the commits
git switch main
git reset --hard origin/main     # put main back where GitHub has it
```
**Already pushed:** leave it (no protection on my private repos, so it's in). Branch next time.

### 2. Typo in the last commit message / forgot a file (not pushed)
```bash
git add forgotten_file.py
git commit --amend               # opens the editor; --no-edit keeps the message
```

### 3. Undo the last commit but keep the changes
```bash
git reset --soft HEAD~1          # changes stay staged
git reset HEAD~1                 # changes stay, unstaged (default --mixed)
```

### 4. Throw away local changes
```bash
git restore path/to/file.py      # one file, back to last commit
git restore --staged file.py     # unstage only (keep the edit)
git restore .                    # ALL unstaged edits (irreversible!)
git clean -n                     # preview deleting untracked files…
git clean -fd                    # …then do it
```

### 5. I committed a secret (`.envs/.production/.django`, an API key)
1. **Rotate the secret first** (new DB password, new Google client secret…). Once it was pushed, assume it's leaked; deleting it from history doesn't un-leak it.
2. Stop tracking + ignore:
   ```bash
   git rm --cached .envs/.production/.django
   echo ".envs/.production/" >> .gitignore
   git commit -m "chore: stop tracking production env"
   ```
3. Only if the old value still matters: purge history with [`git filter-repo`](https://github.com/newren/git-filter-repo), then force-push. Rotating is the real fix.

### 6. A file is tracked but should be ignored
`.gitignore` only affects **untracked** files.
```bash
git rm --cached <file>           # or -r <dir>; the file stays on disk
git commit -m "chore: untrack <file>"
```

---

## Syncing

### 7. `git push` rejected: "fetch first" / "non-fast-forward"
GitHub has commits I don't (merged PR, Claude pushed to my branch, edit in the web UI).
```bash
git pull                         # fetch + merge
git push
```
Never answer this with `--force`; that deletes their commits.

### 8. Conflict in `uv.lock` / `package-lock.json`
Don't hand-edit lock files. Take one side, then let the tool regenerate:
```bash
git checkout --theirs uv.lock    # (--ours for my side)
uv lock                          # recompute from the merged pyproject.toml
git add uv.lock && git commit
```
Same for `package-lock.json` → `npm install`.

### 9. Two branches both added migration `0005_…`
Git merges fine (different file names), but Django complains: *"Conflicting migrations detected"*.
```bash
just manage makemigrations --merge   # creates 0006_merge_… with both as parents
just manage migrate
```

### 10. Switched branch and the database is wrong
The DB volume doesn't switch with git. Branch B's migrations stay applied when I go back to `main`.
```bash
# before leaving branch B: roll its migrations back to main's last one
just manage migrate quizzes 0004
git switch main
# or, if the local data doesn't matter:
just prune && just up && just manage migrate
```

### 11. Errors from files created by Docker
Commands run as root in a container (`docker compose exec`, or images without a `--user`) create root-owned files in the bind mount (`migrations/`, `.mo`).
Symptoms: `Permission denied` on `git switch` / `git pull`, or *"detected dubious ownership"*.
```bash
just fix-ownership               # chown back to me (quiz_craft recipe)
# or: sudo chown -R "$USER": .
```
Don't silence it with `safe.directory '*'`; fix the owner.

### 12. Files show as modified but the content didn't change
```bash
git diff                         # look at the header
```
- `old mode 100644 / new mode 100755` → permission change. Scripts in `compose/` **should** be executable:
  `git update-index --chmod=+x compose/local/django/start`
- Whole file changed, no visible difference → line endings: `git add --renormalize .` (with `.gitattributes` in place).

### 13. My local `main` and `origin/main` diverged
Happens after committing on `main` locally while a PR was merged on GitHub.
```bash
git switch -c rescue             # save my local commits on a branch
git switch main
git reset --hard origin/main     # main = GitHub's main
# then open a PR from `rescue`, or cherry-pick from it
```

### 14. Clean up old branches
```bash
git fetch --prune                               # drop origin/* that GitHub deleted
git gone                                        # alias from my_workflow §8: list local leftovers
git gone | xargs git branch -D                  # delete them
git push origin --delete old-branch             # delete one on GitHub
```
(`git branch --merged` misses **squash**-merged branches, since their commits never land on `main` as-is. That's why `gone` checks the remote instead.)

---

## Recovery & debugging

### 15. I lost commits (bad reset, deleted branch, rebase gone wrong)
```bash
git reflog                       # every place HEAD has been, with hashes
git switch -c recovered <hash>   # bring it back as a branch
```
Reflog is local and kept ~90 days. Uncommitted work isn't in it: commit early.

### 16. Urgent fix needed, I'm mid-feature
```bash
git stash push -m "wip: import"  # shelve (add -u to include untracked files)
git switch main && git switch -c fix/urgent
# … fix, PR, merge …
git switch feature/import && git stash pop
```
Longer interruption → second working folder, no stashing:
`git worktree add ../quiz_craft-hotfix main`

### 17. Something broke, no idea which commit
```bash
git bisect start
git bisect bad                   # current commit is broken
git bisect good v2.0.0           # this one worked
git bisect run uv run pytest quiz_craft/quizzes   # git tests each step for me
git bisect reset
```

### 18. `git pull` on the server refuses
*"Your local changes would be overwritten"* → someone edited a tracked file on the server.
```bash
git status                       # which file?
git diff <file>                  # what was changed? keep it somewhere if needed
git restore <file>               # drop it
git pull
```
Then move that value into a gitignored file (`.env`, `.envs/.production/`) so it can't happen again.

### 19. Dependabot PR has conflicts / is out of date
Comment on the PR: `@dependabot rebase`. Don't push fixes to its branch yourself: once someone else has pushed there, Dependabot stops updating that PR.

### 20. What exactly did Claude change on this branch?
```bash
git diff main...claude/x --stat     # files, since the branch started (3 dots)
git log main..claude/x --oneline    # commits it adds (2 dots)
gh pr diff 151                      # same, from the PR
```
`A..B` = commits in B not in A. `A...B` in `diff` = changes on B since it split from A (ignores what `main` did meanwhile).
