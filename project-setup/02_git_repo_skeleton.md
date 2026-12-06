# Phase 1 — Git Repo Skeleton

Goal: an empty repo, already on GitHub, whose **rules** (what to ignore, line endings, indentation)
are in place **before** any code arrives.

Files produced: `.gitignore`, `.gitattributes`, `.editorconfig`, `README.md`.

> **Why before the code?** All three only act on what comes *after* them:
> a file committed before `.gitignore` stays tracked, and a file committed before `.gitattributes`
> keeps its old line endings until you renormalize it.

---

## 1. Create the folder

```bash
mkdir ~/code/django_starter && cd ~/code/django_starter
git init
```

`git init` creates `.git/`, the whole history database. Delete `.git/` and the folder is no longer a repo.

---

## 2. `.gitattributes` — line endings

```gitattributes
# LF everywhere: shell scripts run inside Linux containers (CRLF breaks them),
# and ruff/prettier expect LF.
* text=auto eol=lf
```

🧠 Windows writes line endings as `\r\n` (CRLF), Linux/macOS as `\n` (LF).
A script saved with CRLF fails in a container with a cryptic `/bin/bash^M: bad interpreter`.
(That's why the quiz_craft Dockerfiles also run `sed -i 's/\r$//g' /start`. It's a second safety net.)

- `text=auto` → Git decides which files are text (binary files are left alone).
- `eol=lf` → text files are checked out with LF on **every** OS.

---

## 3. `.gitignore` — two levels

| Level | File | What goes in it |
|-------|------|-----------------|
| **Global** (your machine) | `~/.config/git/ignore` | junk from *your* OS/editor: `.DS_Store`, `.idea/`, `*.swp` |
| **Project** | `.gitignore` | things *this project* generates or must never commit |

The quiz_craft `.gitignore` is ~280 lines, mostly OS/editor templates. Putting those in the global file keeps
the project file short and readable. (Keep them in the project file instead only if other people,
whose setups you don't control, will work on the repo.)

**Global** (once per machine):

```bash
mkdir -p ~/.config/git
cat >> ~/.config/git/ignore <<'EOF'
.DS_Store
.idea/
.vscode/
*.swp
*~
EOF
```

**Project** `.gitignore`:

```gitignore
# --- Python ---
__pycache__/
*.py[cod]
.venv/

# --- Tool caches ---
.pytest_cache/
.mypy_cache/
.ruff_cache/
.coverage
.coverage.*
htmlcov/

# --- Django ---
staticfiles/
media/
*.mo
db.sqlite3

# --- Node (if a frontend is added later) ---
node_modules/

# --- Secrets: ignored BEFORE they exist ---
.env
.envs/.production/
.envs/.local/*.secrets

# --- Claude Code local settings ---
.claude/settings.local.json
```

🧠 Patterns:
- `name/` → only directories · `/name` → only at the repo root · `*.ext` → anywhere
- `!pattern` → un-ignore (e.g. `.vscode/*` then `!.vscode/settings.json`)
- Already tracked? `.gitignore` won't help: `git rm --cached <file>`, then commit.

---

## 4. `.editorconfig` — formatting rules for any editor

```ini
# https://editorconfig.org
root = true

[*]
charset = utf-8
end_of_line = lf
insert_final_newline = true
trim_trailing_whitespace = true

[*.py]
indent_style = space
indent_size = 4

[*.{html,css,js,ts,tsx,json,yml,yaml,toml,xml}]
indent_style = space
indent_size = 2

# Two trailing spaces = a line break in Markdown, so keep them.
# (Comments go on their own line: inline comments aren't allowed in .editorconfig.)
[*.md]
trim_trailing_whitespace = false

[justfile]
indent_style = space
indent_size = 4
```

🧠 Editors apply this **while you type** (VS Code needs the *EditorConfig* extension; PyCharm has it built in).
`.gitattributes` acts on commit/checkout; `.editorconfig` acts in the editor; pre-commit (Phase 3) **checks** both.

---

## 5. `README.md`

Start small; it grows with each phase.

```markdown
# django_starter

My own Django project template.

## Requirements
git, Docker, uv, just (see CheatSheets/project-setup/01_machine_tools.md)
```

---

## 6. First commit + GitHub

```bash
git add .
git status                       # read it! only the 4 files should be listed
git commit -m "Initial repo skeleton"
gh repo create django_starter --private --source=. --remote=origin --push
```

`gh repo create … --source=. --push` = create the GitHub repo + `git remote add origin …` + `git push -u origin main`, in one command.

---

## ✅ Done when

```bash
git ls-files                      # .editorconfig .gitattributes .gitignore README.md
git ls-files --eol                # every line shows i/lf w/lf
git check-ignore -v .env          # proves .env is ignored, and by which rule
git status                        # "nothing to commit, working tree clean"
gh repo view --web                # opens it on GitHub
```

## Branches (decide now, enforce in Phase 6)

- `main` = always deployable. Work happens on short-lived feature branches → PR → `main`.
- Branch protection on `main` (require PR + green CI) only makes sense once CI exists, so it's in **Phase 6**.
