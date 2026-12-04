# uv Cheat Sheet

One tool for Python versions, virtualenvs, dependencies and CLI tools ([docs](https://docs.astral.sh/uv/)).
Replaces `pyenv` + `venv` + `pip` + `pip-tools` + `pipx`.
How it fits my Django setup: [project-setup Phase 2](./project-setup/03_uv_django_project.md).

---

## Mental model

```
pyproject.toml ──uv lock──▶ uv.lock ──uv sync──▶ .venv/
 (what I want,               (exact versions       (what's installed)
  ranges)                     + hashes, all deps)
```

- Commit `pyproject.toml` **and** `uv.lock`. Never commit `.venv/`.
- `uv run`, `uv add` and `uv remove` keep all three in step automatically.
- Never `pip install` inside a uv project: the next `uv sync` silently removes what pip added.

---

## Install / update

```bash
curl -LsSf https://astral.sh/uv/install.sh | sh    # macOS: brew install uv
uv self update
uv --version
```

## Python versions

| Command | What |
|---------|------|
| `uv python list` | installed + downloadable versions |
| `uv python install 3.14` | download a Python (rarely needed: uv does it on demand) |
| `uv python pin 3.14` | write `.python-version` for this project |
| `uv run python --version` | the Python the project actually uses |

## Start a project

| Command | What |
|---------|------|
| `uv init --bare --python 3.14` | only `pyproject.toml` (my choice for Django) |
| `uv init --app` | app with sample `main.py`, README, `.python-version` |
| `uv init --lib` | installable library (`src/` layout + build system) |
| `git clone … && uv sync` | start working on an existing project |

## Dependencies

| Command | What |
|---------|------|
| `uv add django` | runtime dep → `[project] dependencies` |
| `uv add "django>=6.1,<6.2"` | with a range (stay on a feature release) |
| `uv add "psycopg[c]"` | with extras |
| `uv add --dev pytest` | dev-only → `[dependency-groups] dev` |
| `uv add --group docs mkdocs` | custom group |
| `uv remove <pkg>` | remove (also from lock and venv) |
| `uv add -r requirements.txt` | import an old requirements file |
| `uv tree` | dependency tree |
| `uv tree --outdated` | what has newer versions |
| `uv tree --invert --package sqlparse` | *why* is this installed? |

## Lock & sync

| Command | What |
|---------|------|
| `uv lock` | re-resolve after editing `pyproject.toml` by hand |
| `uv lock --upgrade-package django` | bump one package (within its range) |
| `uv lock --upgrade` | bump everything within ranges |
| `uv lock --check` | fail if lock is stale (CI) |
| `uv sync` | venv = lock (adds **and removes**) |
| `uv sync --locked` | …and fail if the lock is stale (CI, Docker) |
| `uv sync --frozen` | use the lock as-is, don't even check it |
| `uv sync --no-dev` | production: skip dev groups |
| `uv sync --no-install-project` | deps only (Docker layer caching trick, Phase 5) |

## Running things

| Command | What |
|---------|------|
| `uv run python manage.py migrate` | run in the project venv (syncs first) |
| `uv run --env-file .env <cmd>` | with env vars loaded from a file |
| `uv run --with ipython python manage.py shell` | add a package for this run only |
| `uvx ruff check .` | run a tool once in a throwaway env (= `uv tool run`) |
| `source .venv/bin/activate` | old-style activation (fine, rarely needed) |

## Global CLI tools (pipx replacement)

| Command | What |
|---------|------|
| `uv tool install rust-just` | install a CLI in its own isolated env |
| `uv tool list` | installed tools |
| `uv tool upgrade --all` | upgrade them |
| `uv tool uninstall <tool>` | remove |

## Export (for tools that only read requirements.txt)

```bash
uv export --format requirements-txt --no-dev --no-hashes > requirements.txt
```

## Versioning the project

```bash
uv version                 # show
uv version --bump minor    # 0.1.0 → 0.2.0 (writes pyproject.toml)
```

---

## In Docker (pattern from Phase 5/7)

```dockerfile
FROM ghcr.io/astral-sh/uv:python3.14-trixie-slim
ENV UV_COMPILE_BYTECODE=1 UV_LINK_MODE=copy UV_PYTHON_DOWNLOADS=0
# 1) deps only → cached until pyproject.toml/uv.lock change
RUN --mount=type=cache,target=/root/.cache/uv \
    --mount=type=bind,source=uv.lock,target=uv.lock \
    --mount=type=bind,source=pyproject.toml,target=pyproject.toml \
    uv sync --locked --no-install-project
COPY . /app
# 2) then the project
RUN --mount=type=cache,target=/root/.cache/uv uv sync --locked
```

| Env var | Why |
|---------|-----|
| `UV_COMPILE_BYTECODE=1` | precompile `.pyc` → faster container start |
| `UV_LINK_MODE=copy` | no hardlink warnings across cache mounts |
| `UV_PYTHON_DOWNLOADS=0` | use the image's Python, never download one |
| `UV_PROJECT_ENVIRONMENT=/venv` | put the venv somewhere other than `./.venv` |

---

## Troubleshooting

| Symptom | Fix |
|---------|-----|
| `uv: command not found` after install | `source ~/.bashrc` (adds `~/.local/bin` to PATH) |
| "The lockfile needs to be updated" (in CI) | run `uv lock` locally and commit `uv.lock` |
| Conflict in `uv.lock` after a merge | `git checkout --theirs uv.lock && uv lock` (never hand-edit) |
| No wheel for a package on a new Python | stay on the previous Python (`uv python pin`) or wait |
| `psycopg[c]` fails to build locally | needs `libpq-dev` + compiler; or use `psycopg[binary]` for local-only use |
| Disk filling up | `uv cache prune` (or `uv cache clean`) |
| TLS errors behind a corporate proxy | `UV_SYSTEM_CERTS=1` (use the OS certificate store) |
