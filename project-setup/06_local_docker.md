# Phase 5 — Local Docker (+ justfile)

Goal: `just up` starts Django + Postgres + Mailpit; the code on my disk runs inside the container and reloads on save.
Same Postgres version as production, no database installed on my laptop.

Files produced: `compose/local/django/{Dockerfile,start}`, `compose/production/postgres/{Dockerfile,maintenance/}`,
`docker-compose.local.yml`, `.dockerignore`, `justfile`.

> Tested with Docker 29, Compose v5, Postgres 18, Python 3.14 (uv image), psycopg 3.3.
> Reference: [docker_cheat_sheet.md](../docker_cheat_sheet.md) (§ "My Django stack") · [just_cheat_sheet.md](../just_cheat_sheet.md)

---

## 0. The picture

```
 host (my laptop)                         docker network "django_starter_default"
 ┌──────────────┐   bind mount .:/app    ┌──────────────────────────┐
 │ code + editor│ ─────────────────────▶ │ django  (runserver :8000)│──▶ postgres:5432 ──▶ volume (data)
 │ uv .venv     │                        │ venv in /opt/venv        │──▶ mailpit:1025
 └──────────────┘   localhost:8000 ◀──── └──────────────────────────┘     mailpit UI ◀── localhost:8025
```

- Containers reach each other **by service name** (`postgres`, `mailpit`): that's why `POSTGRES_HOST=postgres`.
- The host reaches containers through **published ports** (`8000`, `8025`). Postgres isn't published: nothing on
  the host needs it (`just psql` goes through the container), and it can't clash with a host Postgres on 5432.
- Data lives in a **named volume**: `just down` keeps it, `just prune` deletes it.

---

## 1. Database driver

```bash
uv add "psycopg[binary]"
```

🧠 `psycopg[binary]` ships a pre-compiled libpq inside the wheel: no compiler or `libpq-dev` anywhere
(host, CI, Docker). quiz_craft uses `psycopg[c]`, which compiles against the system libpq: slightly more "native", but every
image then needs `build-essential` + `libpq-dev` and the host needs them for `uv sync`. Switch only if you need a specific libpq.

---

## 2. Postgres image (with backup scripts)

`compose/production/postgres/Dockerfile` (used locally **and** in production)
```dockerfile
FROM docker.io/postgres:18

# backup / backups / restore / rmbackup become commands inside the container.
COPY ./compose/production/postgres/maintenance /usr/local/bin/maintenance
RUN chmod +x /usr/local/bin/maintenance/* \
    && mv /usr/local/bin/maintenance/* /usr/local/bin \
    && rmdir /usr/local/bin/maintenance
```

`compose/production/postgres/maintenance/`: copy it from cookiecutter-django (or quiz_craft), unchanged:
```
maintenance/
├── _sourced/{constants.sh, countdown.sh, messages.sh, yes_no.sh}
├── backup      # pg_dump | gzip > /backups/backup_<timestamp>.sql.gz
├── backups     # ls /backups
├── restore     # dropdb, createdb, gunzip | psql  (stop django first!)
└── rmbackup    # rm one backup
```
They refuse to run as the `postgres` superuser: that's why `POSTGRES_USER` is the project name.

---

## 3. Django image (local)

`compose/local/django/Dockerfile`
```dockerfile
# Local development image: dev dependencies included, code bind-mounted at runtime.
FROM ghcr.io/astral-sh/uv:python3.14-trixie-slim

ENV PYTHONUNBUFFERED=1 \
    UV_COMPILE_BYTECODE=1 \
    UV_LINK_MODE=copy \
    UV_PYTHON_DOWNLOADS=0 \
    # The venv lives OUTSIDE /app, so the `.:/app` bind mount can't hide it
    # and the host's own .venv is never touched.
    UV_PROJECT_ENVIRONMENT=/opt/venv \
    PATH="/opt/venv/bin:$PATH"

WORKDIR /app

# System packages: gettext for translations (compilemessages).
RUN apt-get update \
    && apt-get install --no-install-recommends -y gettext \
    && apt-get clean

# Dependencies first: this layer is rebuilt only when pyproject.toml/uv.lock change.
RUN --mount=type=cache,target=/root/.cache/uv \
    --mount=type=bind,source=pyproject.toml,target=pyproject.toml \
    --mount=type=bind,source=uv.lock,target=uv.lock \
    uv sync --locked --no-install-project

# A user with my host UID, so files created in the bind mount
# (migrations, .mo files) belong to me, not root.
ARG UID=1000
ARG GID=1000
RUN groupadd --gid "${GID}" dev \
    && useradd --uid "${UID}" --gid dev --create-home --shell /bin/bash dev

COPY --chmod=755 ./compose/local/django/start /start

USER dev

CMD ["/start"]
```

`compose/local/django/start`
```bash
#!/bin/bash
# The django service's command in local development.

set -o errexit
set -o pipefail
set -o nounset

python manage.py migrate
exec python manage.py runserver 0.0.0.0:8000
```

🧠 **Line by line, the parts that matter**
| Line | Why |
|------|-----|
| `FROM ghcr.io/astral-sh/uv:python3.14-trixie-slim` | Debian 13 slim + Python 3.14 + uv preinstalled |
| `--mount=type=bind,source=uv.lock…` | the lock file is visible during this `RUN` only: no `COPY`, no extra layer |
| `--mount=type=cache,target=/root/.cache/uv` | uv's download cache survives between builds: rebuilds take seconds |
| `--no-install-project` | deps only. The code arrives via the bind mount at runtime, so it isn't copied at all |
| `UV_PROJECT_ENVIRONMENT=/opt/venv` | quiz_craft keeps the venv in `/app/.venv` and needs an anonymous volume (`- /app/.venv`) to stop the bind mount from hiding it. A venv outside `/app` makes that unnecessary |
| `USER dev` (UID 1000) | `makemigrations` in the container writes files owned by **me**. Fixes the root-owned-files problem (git_scenarios §11) without `just fix-ownership`. Host UID not 1000 (`id -u`)? Build with `--build-arg UID=$(id -u)` |
| `exec python manage.py runserver` | `exec` replaces the shell → runserver is PID 1 → gets `Ctrl-C`/`docker stop` signals |
| `0.0.0.0:8000` | listen on all interfaces *inside* the container; `127.0.0.1` would be unreachable from the host |

⚠️ quiz_craft's local `start` runs `makemigrations` automatically. Don't: migrations are code you write and review, not something a container produces on boot.

---

## 4. `docker-compose.local.yml`

```yaml
# Local development stack: `just up` → http://localhost:8000
volumes:
  django_starter_local_postgres_data: {}
  django_starter_local_postgres_data_backups: {}

services:
  django:
    build:
      context: .
      dockerfile: ./compose/local/django/Dockerfile
    image: django_starter_local_django
    container_name: django_starter_local_django
    depends_on:
      postgres:
        condition: service_healthy   # wait until Postgres accepts connections
      mailpit:
        condition: service_started
    volumes:
      - .:/app:z                     # live code: edit on the host, reload in the container
    env_file:
      - ./.envs/.local/.django
      - ./.envs/.local/.postgres
      - path: ./.envs/.local/.django.secrets
        required: false
    ports:
      - "8000:8000"
    command: /start

  postgres:
    build:
      context: .
      dockerfile: ./compose/production/postgres/Dockerfile
    image: django_starter_production_postgres
    container_name: django_starter_local_postgres
    volumes:
      - django_starter_local_postgres_data:/var/lib/postgresql
      - django_starter_local_postgres_data_backups:/backups
    env_file:
      - ./.envs/.local/.postgres
    healthcheck:
      test: ["CMD-SHELL", "pg_isready -U $${POSTGRES_USER} -d $${POSTGRES_DB}"]
      interval: 2s
      timeout: 5s
      retries: 15

  mailpit:
    image: docker.io/axllent/mailpit:latest
    container_name: django_starter_local_mailpit
    ports:
      - "8025:8025"                  # web UI: every email Django sends lands here
```

Add to `.envs/.local/.django` (Phase 4's `local.py` switches to SMTP when it's set):
```bash
# Email → Mailpit (web UI on http://localhost:8025)
DJANGO_EMAIL_HOST=mailpit
DJANGO_EMAIL_PORT=1025
```

🧠 **Details worth knowing**
- `depends_on: condition: service_healthy` + `healthcheck` replaces the `wait-for-it` script in quiz_craft's entrypoint.
- `$${POSTGRES_USER}`: `$$` = a literal `$` for the **container's** shell. A single `$` would be filled in by compose from the *host* env (empty).
- Postgres 18 volume path: **`/var/lib/postgresql`** (the image declares it as its volume; data sits in `18/docker/` below it).
  quiz_craft mounts `/var/lib/postgresql/18/docker`, which works, but Docker also creates an unnamed volume for the parent, and future `pg_upgrade --link` needs both versions under one mount.
- `:z` on the bind mount is for SELinux hosts (Fedora); harmless elsewhere.
- `env_file` with `required: false` → optional real secrets for local work (Google OAuth keys…).

---

## 5. `.dockerignore`

```gitignore
# Keep the build context small and secrets out of image layers.
.git
.github
.venv
**/__pycache__
.mypy_cache
.ruff_cache
.pytest_cache
htmlcov
.coverage
staticfiles
media
db.sqlite3
node_modules
# Secrets: `COPY . /app` would otherwise bake them into a layer.
.env
.envs/
```

🧠 Without `.venv` here, the whole host venv (hundreds of MB) is sent to the Docker daemon on every build.

---

## 6. `justfile`

```just
# Every `docker compose` call below uses the local stack.
export COMPOSE_FILE := "docker-compose.local.yml"

project := "django_starter"

# List the recipes.
default:
    @just --list --unsorted

# ---------------------------------------------------------------- stack

# Build the images (after changing a Dockerfile, pyproject.toml or uv.lock).
build *args:
    docker compose build {{ args }}

# Start everything in the background: Django :8000, Mailpit :8025.
up:
    docker compose up -d --remove-orphans

# Stop everything (data is kept).
down:
    docker compose down

# Stop everything AND delete the database volume.
prune:
    docker compose down -v

# Follow the logs (all services, or one: `just logs django`).
logs *args:
    docker compose logs -f {{ args }}

# Show the containers and their health.
ps:
    docker compose ps

# ---------------------------------------------------------------- django

# Any manage.py command: `just manage makemigrations`.
manage +args:
    docker compose run --rm django python manage.py {{ args }}

# Django shell (with auto-imports).
shell:
    docker compose run --rm django python manage.py shell

# Any command in a fresh django container: `just run bash`.
run +args:
    docker compose run --rm django {{ args }}

# Create an app inside the project package: `just newapp blog`.
newapp name:
    docker compose run --rm django sh -c \
        "mkdir -p {{ project }}/{{ name }} && django-admin startapp {{ name }} {{ project }}/{{ name }}"
    # startapp writes name = 'blog'; the full dotted path is needed (either quote style)
    sed -i.bak "s/name = .{{ name }}./name = \"{{ project }}.{{ name }}\"/" {{ project }}/{{ name }}/apps.py
    rm {{ project }}/{{ name }}/apps.py.bak
    @echo "Now add \"{{ project }}.{{ name }}\" to INSTALLED_APPS in config/settings/base.py"

# ---------------------------------------------------------------- quality

# Tests against Postgres: `just test -k user -x`.
test *args:
    docker compose run --rm django pytest {{ args }}

# Tests with the coverage report (fails under the floor in pyproject.toml).
coverage:
    docker compose run --rm django sh -c "coverage run -m pytest && coverage report"

# Every pre-commit hook on every file (ruff, mypy, …), on the host.
lint:
    uv run pre-commit run --all-files

# ---------------------------------------------------------------- database

# psql inside the postgres container.
psql:
    docker compose exec postgres sh -c 'psql -U "$POSTGRES_USER" "$POSTGRES_DB"'

# Back up the database to the backups volume.
backup:
    docker compose exec postgres backup

# List the backups.
backups:
    docker compose exec postgres backups

# Restore a backup (stop django first): `just restore backup_2026_01_01T09_00_00.sql.gz`.
restore file:
    docker compose exec postgres restore {{ file }}
```

🧠 `run --rm` vs `exec`: `run` starts a **new** container (works even when the stack is down; `--rm` deletes it after);
`exec` enters the **running** one. Both now reach Postgres because settings read `POSTGRES_*` directly (Phase 4).

---

## 7. Day 1 with the stack

```bash
just build                       # first time: a few minutes; afterwards seconds
just up
just logs django                 # watch it migrate and start (Ctrl-C stops following, not the app)
open http://localhost:8000       # rocket page
just manage createsuperuser
open http://localhost:8000/admin/
open http://localhost:8025       # Mailpit: emails Django sends
```

Daily loop:
| I changed… | Do |
|------------|----|
| Python code / templates | nothing: runserver reloads |
| a model | `just manage makemigrations` → review the file → `just manage migrate` |
| dependencies (`uv add …` on the host) | `just build && just up` |
| `.envs/.local/*` | `just up` (compose recreates containers whose config changed) |
| a Dockerfile | `just build && just up` |

---

## ✅ Done when

```bash
just ps                                          # django running, postgres healthy, mailpit running
curl -s -o /dev/null -w "%{http_code}\n" localhost:8000/     # 200
just run python manage.py shell -c "from django.db import connection; print(connection.vendor)"   # postgresql
docker compose -f docker-compose.local.yml exec django python manage.py shell -c "from django.db import connection; print(connection.vendor)"   # postgresql (exec too!)
just test                                        # passes against Postgres
just newapp probe && ls -l django_starter/probe  # files owned by me, apps.py has "django_starter.probe"
just backup && just backups                      # a .sql.gz is listed
```

Then delete the probe app (`rm -r django_starter/probe`) and commit:
```bash
git add . && git commit -m "feat: local Docker stack (Postgres, Mailpit) and justfile"
```
