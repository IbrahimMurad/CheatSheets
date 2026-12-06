---
name: django-starter
description: Create a new Django project with Ibrahim's standard stack in one run — uv, split settings + custom User, ruff/mypy/pytest/pre-commit, local Docker Compose (Postgres, Mailpit) + justfile, GitHub Actions CI + Dependabot, production images (gunicorn, WhiteNoise, Traefik, nginx), GHCR publishing, server deploy scripts, optional Redis + Celery. Use when asked to start, scaffold, bootstrap or set up a new Django project, instead of writing these files by hand.
---

# django-starter

`new-project.sh` runs the phases of [project-setup/](../project-setup/00_roadmap.md) in order, with **one git commit per phase**, and verifies each one.

## Run it

```bash
~/CheatSheets/django-starter/new-project.sh                    # asks, cookiecutter-style
~/CheatSheets/django-starter/new-project.sh --no-input \
  project_name="Quiz Craft" github_owner=IbrahimMurad domain=quiz.example.com use_celery=y
~/CheatSheets/django-starter/new-project.sh --tools-only       # Phase 0 only: check/install tools
```

The project folder is created at `<output-dir>/<project_slug>` (default: current folder; `-o DIR` to change).

| Option | Effect |
|--------|--------|
| `--no-input` | Ask nothing: defaults + `key=value` answers |
| `-o DIR` | Parent folder of the new project |
| `--tools-only` | Phase 0 and stop |
| `--no-install` | Phase 0 checks only, never installs |
| `--install-all` | With `--no-input`, also install optional docker + gh |

| Answer key | Default | Used for |
|------------|---------|----------|
| `project_name` | My Project | README title |
| `project_slug` | from the name (`quiz_craft`) | package folder, DB name, container + image names |
| `description` | A Django project. | pyproject, README |
| `github_owner` | `gh` login, else placeholder | GHCR image names (lowercased) |
| `domain` | example.com | `.envs/.production.example`, server `.env` |
| `time_zone` | system zone | `DJANGO_TIME_ZONE` |
| `python_version` | 3.14 | uv pin, Dockerfiles, ruff/mypy target |
| `django_version` | 6.1 (min) | `django>=6.1,<6.2` |
| `use_celery` | n | Redis cache + Celery worker/beat (+ flower locally) |
| `github_repo` | none | `none` / `private` / `public`: `gh repo create … --push` |
| `run_docker_checks` | y if Docker runs | build images + pytest in Docker (≈1 min more) |

## What runs

| Phase | Does | Verifies |
|-------|------|----------|
| 0 Tools | git, curl, uv, just required; docker, gh optional. Installs missing ones for the OS (apt, dnf, yum, pacman, zypper, apk, brew, winget); git identity | versions, daemon, `gh auth` |
| 1 Git | `git init` (main), .gitignore/.gitattributes/.editorconfig/README | secrets are ignored |
| 2 Django | `uv init --bare`, pin Python, `uv add django django-environ`, config/ + users app | `makemigrations users`, `check` |
| 3 Quality | dev deps, `[tool.*]` config, pre-commit, tests | pytest + coverage floor |
| 4 Env | `.envs/.local`, `.envs/.production.example`, psycopg | ignore rules |
| 5 Docker | local Dockerfile/start, postgres + backups, compose, justfile | compose config; build + pytest in Docker |
| 6 CI | ci.yml, dependabot.yml | no missing migrations |
| 7 Prod | production settings/Dockerfile, Traefik, nginx, gunicorn + WhiteNoise | production `check`; image build |
| 8 GHCR | build-images.yml, docker-compose.ghcr.yml, server.env | overlay has no `build:` |
| 9 Deploy | compose/production/{make-envs,deploy} | `bash -n` |
| + Celery | if `use_celery=y`: deps, settings, compose services, a task + test | pytest (eager), compose config |
| gh | if `github_repo` ≠ none and gh is logged in | push |

Before each commit, pre-commit runs on every file (a 2nd pass must be clean).

## For Claude (when using this skill)

- Ask the user for `project_name`, `github_owner`, `domain`, `use_celery`, `github_repo` if not given; then run with `--no-input` and those `key=value`s. Don't hand-write the files.
- Screen output is short; the full log path is printed first and last (`~/.local/state/django-starter/*.log`). On `✗`, read the log, fix the cause, delete the half-made folder, rerun.
- Don't use `github_repo=private|public` without the user's go-ahead: it creates a repo and pushes.
- After it finishes, project-specific work starts (apps, models). For changes to the *template*, edit `templates/<phase>/` here and run the script once to verify.

## How it's built

```
new-project.sh        entry: options, order of phases
lib/log.sh            phases, ✓/✗ steps, log file, summary
lib/prompt.sh         cookiecutter-style ask / ask_yn / ask_choice
lib/questions.sh      the questions + derived values
lib/os.sh             OS + package manager detection, one installer per tool
lib/render.sh         templates → files (@@TOKENS@@, # >>> feature blocks)
lib/project.sh        commit_phase, docker helpers
phases/NN_*.sh        one function per phase
templates/NN_*/       the files each phase adds, mirroring the project tree
```

Templates: `@@SLUG@@`, `@@DIST@@`, `@@NAME@@`, `@@DESCRIPTION@@`, `@@OWNER@@`, `@@DOMAIN@@`, `@@TZ@@`, `@@PY@@`, `@@PY_NODOT@@` (also in paths). Lines between `# >>> celery` and `# <<< celery` are kept only when that feature is on; a later phase re-renders a file after enabling a feature (`whitenoise` in Phase 7, `celery` in the add-on).

Use as a Claude Code skill: `ln -s ~/CheatSheets/django-starter ~/.claude/skills/django-starter`
