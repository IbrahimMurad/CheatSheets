# Project Setup Roadmap (my own "cookiecutter-django")

The setup I keep repeating in `quiz_craft` and `yawmia`, as an ordered map.
Every phase was built by hand on an empty project and verified; the guides hold the exact, working files.

| File | Phase | Tool cheat sheets |
|------|-------|-------------------|
| [01_machine_tools.md](./01_machine_tools.md) | 0 · Machine tools | [ssh](../ssh_cheat_sheet.md) |
| [02_git_repo_skeleton.md](./02_git_repo_skeleton.md) | 1 · Git repo skeleton | [git](../git_github_cheat_sheet.md) · [my workflow](../git_my_workflow.md) · [scenarios](../git_scenarios.md) |
| [03_uv_django_project.md](./03_uv_django_project.md) | 2 · uv + Django | [uv](../uv_cheat_sheet.md) · [django](../django_cheat_sheet.md) |
| [04_quality_gates.md](./04_quality_gates.md) | 3 · Quality gates | [ruff & mypy](../ruff_mypy_cheat_sheet.md) · [pytest](../pytest_cheat_sheet.md) · [pre-commit](../pre_commit_cheat_sheet.md) |
| [05_env_settings.md](./05_env_settings.md) | 4 · Env files + settings | [django §16–17](../django_cheat_sheet.md) |
| [06_local_docker.md](./06_local_docker.md) | 5 · Local Docker + justfile | [docker](../docker_cheat_sheet.md#my-django-stack) · [just](../just_cheat_sheet.md) · [postgres](../postgresql_cheat_sheet.md#backups-in-docker) |
| [07_ci_github_actions.md](./07_ci_github_actions.md) | 6 · CI + Dependabot | [github actions](../github_actions_cheat_sheet.md) |
| [08_production_images.md](./08_production_images.md) | 7 · Production images | [reverse proxy](../reverse_proxy_cheat_sheet.md) · [django §19](../django_cheat_sheet.md) |
| [09_ghcr_registry.md](./09_ghcr_registry.md) | 8 · Publish to GHCR | [github actions](../github_actions_cheat_sheet.md) |
| [10_deploy_server.md](./10_deploy_server.md) | 9 · Server & deploys | [ssh](../ssh_cheat_sheet.md) · [postgres](../postgresql_cheat_sheet.md#backups-in-docker) |
| [11_addons.md](./11_addons.md) | Add-ons · Redis + Celery | [redis](../redis.md) |

(File number = reading order; the roadmap is 00, so Phase N is file N+1.)

---

## The one idea behind the order

Every layer **consumes files produced by the layer below it**. That is the whole reason for the order:

```
            ┌──────────────────────────────────────────┐
   Phase 9  │ Server        pulls images, reads .env   │  ← needs images in a registry
   Phase 8  │ Registry      GHCR, docker-compose.ghcr  │  ← needs production Dockerfiles
   Phase 7  │ Prod images   multi-stage Dockerfiles    │  ← needs a working app + settings
   Phase 6  │ CI            GitHub Actions             │  ← runs pre-commit + the local compose
   Phase 5  │ Local Docker  compose + Dockerfile       │  ← COPYs pyproject.toml + uv.lock, reads .envs
   Phase 4  │ Env files     .envs/                     │  ← read by settings (django-environ)
   Phase 3  │ Quality gates ruff, mypy, pytest, hooks  │  ← configured inside pyproject.toml
   Phase 2  │ Python + Django  uv, pyproject, settings │  ← lives inside the git repo
   Phase 1  │ Git repo      .gitignore, .editorconfig  │
   Phase 0  │ My machine    git, docker, uv, just      │
            └──────────────────────────────────────────┘
```

> **Why not start with Docker?** The Dockerfile does `uv sync` from `pyproject.toml` + `uv.lock`.
> No lock file → nothing to build. Docker *packages* a project; it doesn't create one.

---

## The phases

```mermaid
flowchart TD
    P0[0 · Machine tools] --> P1[1 · Git repo skeleton]
    P1 --> P2[2 · uv + Django project]
    P2 --> P3[3 · Quality gates]
    P2 --> P4[4 · Env files + settings]
    P3 --> P5[5 · Local Docker + justfile]
    P4 --> P5
    P5 --> P6[6 · CI on GitHub Actions]
    P6 --> CODE((▶ Start coding))
    P6 --> P7[7 · Production images]
    P7 --> P8[8 · Publish to GHCR]
    P8 --> P9[9 · Deploy to a server]
```

| # | Phase | You produce | Done when… | Concept to learn |
|---|-------|-------------|------------|------------------|
| 0 | **Machine tools** (once per laptop) | — install `git`, Docker Engine + compose plugin, `uv`, `just`, `gh` | `docker compose version`, `uv --version`, `just --version` all work | Docker daemon vs CLI; why `uv` replaces pip/venv/pyenv |
| 1 | **Git repo skeleton** | `.gitignore`, `.gitattributes`, `.editorconfig`, `README.md`, GitHub remote | first commit pushed to `main` | line endings (`lf`) and why they break shell scripts in containers |
| 2 | **Python + Django via uv** | `.python-version`, `pyproject.toml`, `uv.lock`, `manage.py`, `config/` (settings split: `base / local / test / production`), `<project>/` package | `uv run python manage.py runserver` shows the rocket page (SQLite is fine here) | `uv add` vs `uv add --dev`; lock files; why settings are split |
| 3 | **Quality gates** | `[tool.ruff]`, `[tool.mypy]`, `[tool.pytest.ini_options]`, `[tool.coverage]` in `pyproject.toml`; `.pre-commit-config.yaml` | `uv run pre-commit run --all-files` passes; `uv run pytest` runs | what a git hook is; formatter vs linter vs type checker |
| 4 | **Env files + settings** | `.envs/.local/.django`, `.envs/.local/.postgres` (committed, dev-only values); `.envs/.production.example/` (committed); `.envs/.production/` (gitignored); settings read them with `django-environ` | settings have **no** hard-coded secrets / DB URLs | 12-factor config; what is safe to commit |
| 5 | **Local Docker** | `compose/local/django/{Dockerfile,start}`, `compose/production/postgres/` (+ `maintenance/` backup scripts), `docker-compose.local.yml` (django, postgres, mailpit), `.dockerignore`, `justfile` | `just build && just up` → app on `:8000` talking to Postgres; `just manage migrate` works | image vs container vs volume; bind mount; why there's **no entrypoint** (`exec` skips it); venv outside the bind mount |
| 6 | **CI** | `.github/workflows/ci.yml` (job 1: pre-commit · job 2: `uv sync` → `makemigrations --check` → `migrate` → `pytest` + coverage, Postgres as a service container), `.github/dependabot.yml` | a PR shows green checks | jobs vs steps; service containers; caching uv |
| ▶ | **Start coding** | `just newapp <name>` → first app, first model, first test | — | — |
| 7 | **Production images** | `compose/production/django/{Dockerfile,start}` (multi-stage, non-root user, gunicorn), `compose/production/{traefik,nginx}/`, `docker-compose.production.yml` | `docker compose -f docker-compose.production.yml up` works locally | multi-stage builds; reverse proxy; TLS via Let's Encrypt; static vs media files |
| 8 | **Publish to GHCR** | `.github/workflows/build-images.yml`, `docker-compose.ghcr.yml` overlay | images appear under *Packages* on GitHub, tagged `latest` + commit SHA | registries; image tags; compose file overlays (`COMPOSE_FILE=a.yml:b.yml`) |
| 9 | **Deploy to a server** | `compose/production/{make-envs,deploy}`, `.envs/.production.example/server.env`; on the server: `.env` + `.envs/.production/*` | `compose/production/deploy` → `git pull → pull :<sha> → migrate → up -d`, site on HTTPS | SSH users/keys; restart policies; pinned image tags; backups |

> **Phases 7–9 can wait**, but doing them early with an empty "hello world" app (a *walking skeleton*)
> is cheaper than debugging production setup on a big app later.

---

## Target tree (what "done" looks like)

```
my_project/
├── .github/
│   ├── workflows/{ci.yml, build-images.yml}        # 6, 8
│   └── dependabot.yml                              # 6
├── .envs/
│   ├── .local/{.django, .postgres}                 # 4  committed (dev values)
│   ├── .production.example/{.django, .postgres, server.env}  # 4, 9  committed (templates)
│   └── .production/                                # 4  GITIGNORED (real secrets, server only)
├── compose/
│   ├── local/django/{Dockerfile, start}            # 5
│   └── production/
│       ├── django/{Dockerfile, start}              # 7  (no entrypoint: settings read POSTGRES_*)
│       ├── postgres/{Dockerfile, maintenance/}     # 5
│       ├── traefik/{Dockerfile, dynamic.yml}       # 7
│       ├── nginx/{Dockerfile, default.conf}        # 7
│       └── make-envs  deploy                       # 9  server scripts
├── config/
│   ├── settings/{base, local, test, production}.py # 2, 4
│   ├── urls.py  wsgi.py  asgi.py                   # 2
├── locale/.gitkeep                                 # 7  (compilemessages needs it)
├── my_project/                                     # 2  ← your apps go here
│   ├── users/                                      # 2  custom User, from day one
│   ├── static/  templates/  media/
├── docker-compose.local.yml                        # 5
├── docker-compose.production.yml                   # 7
├── docker-compose.ghcr.yml                         # 8
├── justfile                                        # 5
├── pyproject.toml  uv.lock  .python-version        # 2, 3
├── .pre-commit-config.yaml                         # 3
├── .dockerignore  .editorconfig  .gitignore        # 1, 5
├── manage.py                                       # 2
└── README.md                                       # 1
```

---

## Add-ons (plug in after Phase 5, only when the project needs them)

- **Redis + Celery** (worker, beat, flower): background jobs. Same image as `django`, different `command`. See [11_addons.md](./11_addons.md).
- **Frontend container** (`compose/local/node/`): when there's a separate React/Vite app (yawmia).
- **Tailwind build stage**: Node only at build time (quiz_craft).
- **Private media**: Django checks permission, then nginx serves the file via `X-Accel-Redirect` ([reverse proxy](../reverse_proxy_cheat_sheet.md#private-media-permission-checked-downloads)).

---

## New project checklist (the short version)

> **Automated:** [`django-starter/new-project.sh`](../django-starter/SKILL.md) runs Phases 0–9 (+ Celery) for you. The manual steps below are what it does.

1. `uv init --bare`, pin Python, `uv add django django-environ "psycopg[binary]"`, `django-admin startproject config .`, then the users app *before* touching `AUTH_USER_MODEL` (Phase 2).
2. Copy from the last project: the `pyproject.toml` tool sections, `.pre-commit-config.yaml`, `.envs/`, `compose/`, the three compose files, `justfile`, `.github/`, `.dockerignore`, `.gitignore`. Then rename the project everywhere: `grep -rn old_name`.
3. `uv run pre-commit install && uv run pre-commit run --all-files`.
4. `just build && just up && just manage migrate && just test`.
5. Push → CI green → GHCR images appear → first deploy on a server (Phase 9 §1–2).
6. Start coding: `just newapp <name>`.

## Final step (later): turn it into a template

Once every phase is a cheat sheet, freeze the result as a **Copier** (or Cookiecutter) template.
Copier can also *update* old projects when the template changes — cookiecutter can't.

## Reference

- Real examples: `quiz_craft` (single Django app), `yawmia` (`backend/` + `frontend/` split).
- Origin: [cookiecutter-django](https://github.com/cookiecutter/cookiecutter-django) — generate a throwaway project from it to compare against mine.
