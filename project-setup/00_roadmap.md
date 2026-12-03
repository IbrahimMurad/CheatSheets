# Project Setup Roadmap (my own "cookiecutter-django")

The setup I keep repeating in `quiz_craft` and `yawmia`, as an ordered map.
Each phase gets its own file once I've built it by hand: [Phase 0 — Machine tools](./01_machine_tools.md) · [Phase 1 — Git repo skeleton](./02_git_repo_skeleton.md) · [Phase 2 — uv + Django](./03_uv_django_project.md).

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
| 5 | **Local Docker** | `compose/local/django/{Dockerfile,start}`, `compose/production/django/entrypoint`, `compose/production/postgres/` (+ `maintenance/` backup scripts), `docker-compose.local.yml` (django, postgres, redis, mailpit…), `.dockerignore`, `justfile` | `just build && just up` → app on `:8000` talking to Postgres; `just manage migrate` works | image vs container vs volume; bind mount; entrypoint vs command; why `/app/.venv` is an anonymous volume |
| 6 | **CI** | `.github/workflows/ci.yml` (job 1: pre-commit · job 2: build local image → `makemigrations --check` → `migrate` → `pytest` + coverage), `.github/dependabot.yml` | a PR shows green checks | jobs vs steps; build cache (`type=gha`); why CI reuses the *local* compose file |
| ▶ | **Start coding** | `just newapp <name>` → first app, first model, first test | — | — |
| 7 | **Production images** | `compose/production/django/{Dockerfile,start}` (multi-stage, non-root user, gunicorn), `compose/production/{traefik,nginx}/`, `docker-compose.production.yml` | `docker compose -f docker-compose.production.yml up` works locally | multi-stage builds; reverse proxy; TLS via Let's Encrypt; static vs media files |
| 8 | **Publish to GHCR** | `.github/workflows/build-images.yml`, `docker-compose.ghcr.yml` overlay | images appear under *Packages* on GitHub, tagged `latest` + commit SHA | registries; image tags; compose file overlays (`COMPOSE_FILE=a.yml:b.yml`) |
| 9 | **Deploy to a server** | server `.env` (`COMPOSE_FILE`, `IMAGE_TAG`, domain), `.envs/.production/*` on the server, `scripts/deploy.sh`, `DEPLOY.md` | `git pull → docker compose pull → migrate → up -d` serves the site over HTTPS | SSH users/keys; restart policies; backups |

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
│   ├── .production.example/                        # 4  committed (templates)
│   └── .production/                                # 4  GITIGNORED (real secrets)
├── compose/
│   ├── local/django/{Dockerfile, start}            # 5
│   └── production/
│       ├── django/{Dockerfile, entrypoint, start}  # 5 (entrypoint), 7
│       ├── postgres/{Dockerfile, maintenance/}     # 5
│       ├── traefik/  nginx/                        # 7
├── config/
│   ├── settings/{base, local, test, production}.py # 2, 4
│   ├── urls.py  wsgi.py  asgi.py                   # 2
├── my_project/                                     # 2  ← your apps go here
├── docker-compose.local.yml                        # 5
├── docker-compose.production.yml                   # 7
├── docker-compose.ghcr.yml                         # 8
├── justfile                                        # 5
├── pyproject.toml  uv.lock  .python-version        # 2, 3
├── .pre-commit-config.yaml                         # 3
├── .dockerignore  .editorconfig  .gitignore        # 1, 5
├── manage.py                                       # 2
└── README.md  DEPLOY.md                            # 1, 9
```

---

## Add-ons (plug in after Phase 5, only when the project needs them)

- **Redis + Celery** (worker, beat, flower) — background jobs. Same image as `django`, different `command`.
- **Frontend container** (`compose/local/node/`) — when there's a separate React/Vite app (yawmia).
- **Mailpit** — catches outgoing emails locally on `:8025`.
- **Tailwind build stage** — Node only at build time (quiz_craft).

## Final step (later): turn it into a template

Once every phase is a cheat sheet, freeze the result as a **Copier** (or Cookiecutter) template.
Copier can also *update* old projects when the template changes — cookiecutter can't.

## Reference

- Real examples: `quiz_craft` (single Django app), `yawmia` (`backend/` + `frontend/` split).
- Origin: [cookiecutter-django](https://github.com/cookiecutter/cookiecutter-django) — generate a throwaway project from it to compare against mine.
