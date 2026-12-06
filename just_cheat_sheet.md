# just Cheat Sheet

A **command runner**: short names for long commands, saved in a `justfile` at the repo root ([manual](https://just.systems/man/en/)).
Not a build system: recipes always run (no file timestamps like `make`). My template: [project-setup Phase 5](./project-setup/06_local_docker.md).

```bash
uv tool install rust-just        # or: brew install just / apt install just
```

---

## Running

| Command | What |
|---------|------|
| `just` | run the first recipe (mine: `default` → lists the recipes) |
| `just --list` / `just -l` | list recipes with their doc comments |
| `just <recipe> [args…]` | run one: `just manage migrate` |
| `just --dry-run <recipe>` / `-n` | print the commands without running them |
| `just --show <recipe>` | print a recipe's source |
| `just --choose` | pick a recipe interactively (needs `fzf`) |
| `just --evaluate` | print all variables |
| `just -f path/justfile …` | use another justfile |
| `just --fmt --unstable` | format the justfile |

`just` finds the `justfile` by walking **up** from the current folder, and runs recipes **in the justfile's folder**.

---

## Writing recipes

```just
# Comment right above a recipe = its description in `just --list`.
up:
    docker compose up -d

# Parameters: required, default, variadic (+ = one or more, * = zero or more)
greet name greeting="Hello":
    echo "{{ greeting }}, {{ name }}"

manage +args:
    docker compose run --rm django python manage.py {{ args }}

logs *args:
    docker compose logs -f {{ args }}

# Dependencies: run `build` before `up-fresh`
up-fresh: build up

# @ = don't echo the command before running it
default:
    @just --list --unsorted
```

Indent with **spaces or tabs, but consistently** within a recipe (my `.editorconfig`: 4 spaces).

## Variables & environment

```just
project := "django_starter"                       # just variable → {{ project }}
export COMPOSE_FILE := "docker-compose.local.yml"  # exported → env var for every recipe
git_sha := `git rev-parse --short HEAD`            # backticks = command output
image := env("IMAGE", "default-value")             # read env var with fallback

set dotenv-load        # load .env into recipes' environment (I don't: compose reads it)
```

## Each line = its own shell

```just
# ❌ cd doesn't carry over: each line runs in a new shell
broken:
    cd backend
    uv run pytest          # runs in the repo root!

# ✅ same line
works:
    cd backend && uv run pytest

# ✅ shebang recipe = one script
script:
    #!/usr/bin/env bash
    set -euo pipefail
    cd backend
    uv run pytest
```

## Control

```just
# Continue even if this line fails
clean:
    -rm -r htmlcov

# Confirm before running
[confirm("Delete the database volume?")]
prune:
    docker compose down -v

# OS-specific
[linux]
open-site:
    xdg-open http://localhost:8000
[macos]
open-site:
    open http://localhost:8000

# Group in `just --list`
[group('database')]
backup:
    docker compose exec postgres backup

# Hide from the list (leading underscore or [private])
_helper:
    echo hidden
```

---

## Patterns from my projects

| Recipe | Command | Notes |
|--------|---------|-------|
| `manage +args` | `docker compose run --rm django python manage.py {{ args }}` | `run --rm`: fresh container, deleted after |
| `test *args` | `docker compose run --rm django pytest {{ args }}` | `just test -k user -x` passes the flags through |
| `psql` | `docker compose exec postgres sh -c 'psql -U "$POSTGRES_USER" "$POSTGRES_DB"'` | single quotes: vars expand **inside** the container |
| `lint` | `uv run pre-commit run --all-files` | host, not container |
| `newapp name` | startapp inside container + `sed` on `apps.py` | see Phase 5 |

## Gotchas

| Problem | Fix |
|---------|-----|
| `cd` "doesn't work" | each line is a new shell: `&&` or a shebang recipe |
| `$VAR` empty | it's expanded by the shell **running the line**: export it from just (`export X := …`) or set it in the line |
| Need a literal `{{` | write `{{ "{{" }}` |
| Tabs/spaces error | one style per recipe |
| Recipe arg with spaces | quote at the call site: `just greet "Ali Murad"` and inside: `"{{ name }}"` |
| `just: command not found` | `~/.local/bin` not in PATH (uv tool) → `source ~/.bashrc` |
