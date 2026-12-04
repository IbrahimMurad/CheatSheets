# Phase 7 — Production images & stack

Goal: a **small, non-root, self-contained** Django image, plus the services around it, runnable with one `docker compose up`.

Files produced:
- `compose/production/django/{Dockerfile,start}`
- `compose/production/traefik/{Dockerfile,dynamic.yml}`
- `compose/production/nginx/{Dockerfile,default.conf}`
- `compose/production/postgres/Dockerfile` (exists since Phase 5)
- `docker-compose.production.yml`
- Settings changes (WhiteNoise, `STORAGES`, `LOCALE_PATHS`)

> Verified end to end:
> - HTTP → 301 → HTTPS; `/admin/` 404; the secret admin path 302 → login.
> - Static is gzip-compressed with immutable cache headers; HSTS is on; nginx serves media.
> - The process runs as `django`; `check --deploy` is clean.
> - Image: 271 MB (local image: 595 MB).
>
> Reference: [docker_cheat_sheet.md § My Django stack](../docker_cheat_sheet.md#my-django-stack) · [reverse_proxy_cheat_sheet.md](../reverse_proxy_cheat_sheet.md)

---

## 0. The picture

```
internet → traefik :80/:443 (TLS, Let's Encrypt) ─┬─▶ django:5000  gunicorn + WhiteNoise (/static/)
                                                  └─▶ nginx:80     /media/ (uploads, read-only volume)
           django ─▶ postgres:5432
```

| Decision | Why |
|----------|-----|
| **Static via WhiteNoise**, built into the image | The image is complete: no shared volume, no `collectstatic` on the server, hashed names → cache forever |
| **Media via nginx** | Uploads live in a volume and change at runtime. Python shouldn't stream files |
| **Traefik** in front | Automatic Let's Encrypt certificates and HTTP→HTTPS redirect, all in config |
| **No `migrate` in `start`** | The deploy script migrates *before* new containers start (Phase 9) |
| Local vs production images | Local: dev deps, bind-mounted code, runserver. Production: no dev deps, code copied in, gunicorn |

---

## 1. Settings changes

```bash
uv add gunicorn whitenoise
mkdir -p locale && touch locale/.gitkeep
```

`config/settings/base.py`:

```python
MIDDLEWARE = [
    "django.middleware.security.SecurityMiddleware",
    "whitenoise.middleware.WhiteNoiseMiddleware",  # right after SecurityMiddleware
    ...
]
...
USE_I18N = True
LOCALE_PATHS = [BASE_DIR / "locale"]  # compilemessages fails if it finds no locale dir
```

`config/settings/production.py`:

```python
STORAGES = {
    "default": {"BACKEND": "django.core.files.storage.FileSystemStorage"},
    "staticfiles": {
        "BACKEND": "whitenoise.storage.CompressedManifestStaticFilesStorage",
    },
}
```

> `CompressedManifest…` renames `base.css` → `base.6f1c2e.css` and writes `.gz`/`.br` copies. A `{% static %}` file that doesn't exist **crashes the template in production** (in local it doesn't), so `collectstatic` at build time catches it early.

---

## 2. `compose/production/django/Dockerfile` — multi-stage

```dockerfile
# ------------------------------------------------------------------ build
FROM ghcr.io/astral-sh/uv:python3.14-trixie-slim AS build

ENV UV_COMPILE_BYTECODE=1 \
    UV_LINK_MODE=copy \
    UV_PYTHON_DOWNLOADS=0

WORKDIR /app

RUN apt-get update \
    && apt-get install --no-install-recommends -y gettext \
    && apt-get clean

# 1) Dependencies only (cached until pyproject.toml/uv.lock change). No dev deps.
RUN --mount=type=cache,target=/root/.cache/uv \
    --mount=type=bind,source=pyproject.toml,target=pyproject.toml \
    --mount=type=bind,source=uv.lock,target=uv.lock \
    uv sync --locked --no-dev --no-install-project

# 2) The code.
COPY . /app

# 3) Static files and translations are built INTO the image. The settings need
#    these variables to load; nothing here touches a database or sends email.
RUN DJANGO_SETTINGS_MODULE=config.settings.production \
    DJANGO_SECRET_KEY=build-only \
    DJANGO_ALLOWED_HOSTS=build \
    DJANGO_EMAIL_HOST=build \
    POSTGRES_HOST=build POSTGRES_DB=build POSTGRES_USER=build POSTGRES_PASSWORD=build \
    sh -c "/app/.venv/bin/python manage.py collectstatic --noinput \
        && /app/.venv/bin/python manage.py compilemessages --ignore=.venv"

# ------------------------------------------------------------------ run
# Same Debian + Python as the build stage, so the venv's interpreter path exists.
FROM python:3.14-slim-trixie AS run

ENV PYTHONUNBUFFERED=1 \
    PATH="/app/.venv/bin:$PATH" \
    DJANGO_SETTINGS_MODULE=config.settings.production

WORKDIR /app

RUN groupadd --system django \
    && useradd --system --gid django --home /app django

COPY --from=build --chown=django:django /app /app
COPY --chmod=755 ./compose/production/django/start /start

# A new volume is seeded from this folder, so it must already belong to `django`.
RUN mkdir -p /app/django_starter/media \
    && chown django:django /app/django_starter/media

USER django

EXPOSE 5000
CMD ["/start"]
```

| Line | Lesson |
|------|--------|
| `AS build` / `AS run` | **Multi-stage**: uv, gettext and caches stay in `build`. Only `/app` is copied over → 271 MB |
| `UV_COMPILE_BYTECODE=1` | `.pyc` files are compiled once at build, so the container starts faster |
| `UV_LINK_MODE=copy` | The cache is a mount, so hard links to it would break. Copy instead |
| deps before `COPY .` | Layer caching: a code change doesn't reinstall packages |
| Throwaway env in `RUN` | Production settings have no defaults (on purpose), so they need *some* value to import |
| `--ignore=.venv` | Otherwise compilemessages also compiles every package's `.po` files |
| `USER django` | A hacked app process can't write the code or install anything |

### `compose/production/django/start`

```bash
#!/bin/bash
# No `migrate` here: the deploy script migrates BEFORE the new containers start.
# --no-control-socket: gunicorn 27+ otherwise creates ~/.gunicorn/ (unused here),
# in a folder the django user can't write.
set -o errexit
set -o pipefail
set -o nounset

exec gunicorn config.wsgi \
    --bind 0.0.0.0:5000 \
    --workers "${GUNICORN_WORKERS:-2}" \
    --timeout 60 \
    --access-logfile - \
    --no-control-socket
```

`exec` replaces the shell with gunicorn, so `docker stop` reaches gunicorn and it shuts down gracefully.

---

## 3. Traefik — `compose/production/traefik/`

`Dockerfile`:

```dockerfile
FROM docker.io/traefik:v3.8

# Traefik refuses an acme.json that others can read.
RUN mkdir -p /etc/traefik/acme \
    && touch /etc/traefik/acme/acme.json \
    && chmod 600 /etc/traefik/acme/acme.json

COPY ./compose/production/traefik/dynamic.yml /etc/traefik/dynamic.yml
```

`dynamic.yml` (the routing; the domain comes from the env, not the repo):

```yaml
http:
  routers:
    django:
      rule: 'Host(`{{ env "DOMAIN" }}`)'
      entryPoints: [web-secure]
      middlewares: [security-headers]
      service: django
      tls:
        certResolver: letsencrypt
    # Longer rule = higher priority, so /media/ wins over `django`.
    media:
      rule: 'Host(`{{ env "DOMAIN" }}`) && PathPrefix(`/media/`)'
      entryPoints: [web-secure]
      middlewares: [security-headers]
      service: nginx
      tls:
        certResolver: letsencrypt

  middlewares:
    security-headers:
      headers:
        contentTypeNosniff: true
        referrerPolicy: same-origin

  services:
    django:
      loadBalancer:
        servers:
          - url: http://django:5000
    nginx:
      loadBalancer:
        servers:
          - url: http://nginx:80
```

> Traefik has two kinds of config: **static** (entry points, certificate resolvers; set once at start) and **dynamic** (routers, middlewares, services). Here static = command flags in compose, dynamic = this file.

## 4. nginx — `compose/production/nginx/`

```dockerfile
FROM docker.io/nginx:1.31-alpine
COPY ./compose/production/nginx/default.conf /etc/nginx/conf.d/default.conf
```

```nginx
# Serves user uploads (the media volume, mounted read-only).
server {
    listen 80;
    server_name _;

    location /media/ {
        alias /usr/share/nginx/media/;
        add_header X-Content-Type-Options "nosniff" always;
        expires 7d;
    }

    location / {
        return 404;
    }
}
```

> **Private files** (only some users may see them): don't use a public `/media/`. Use Django to check permission, then `X-Accel-Redirect` to an `internal` nginx location (that's how yawmia does it).

---

## 5. `docker-compose.production.yml`

```yaml
# On the server, ./.env (gitignored) provides DOMAIN, ACME_EMAIL and (Phase 8) COMPOSE_FILE / IMAGE_TAG.
volumes:
  production_postgres_data: {}
  production_postgres_data_backups: {}
  production_traefik: {}
  production_django_media: {}

services:
  django: &django
    build:
      context: .
      dockerfile: ./compose/production/django/Dockerfile
    image: django_starter_production_django
    restart: unless-stopped          # back after a crash or reboot; a deliberate `stop` stays stopped
    depends_on:
      postgres:
        condition: service_healthy
    volumes:
      - production_django_media:/app/django_starter/media
    env_file:
      - ./.envs/.production/.django
      - ./.envs/.production/.postgres
    command: /start

  postgres:
    build:
      context: .
      dockerfile: ./compose/production/postgres/Dockerfile
    image: django_starter_production_postgres
    restart: unless-stopped
    volumes:
      - production_postgres_data:/var/lib/postgresql
      - production_postgres_data_backups:/backups
    env_file:
      - ./.envs/.production/.postgres
    healthcheck:
      test: ["CMD-SHELL", "pg_isready -U $${POSTGRES_USER} -d $${POSTGRES_DB}"]
      interval: 5s
      timeout: 5s
      retries: 10

  traefik:
    build:
      context: .
      dockerfile: ./compose/production/traefik/Dockerfile
    image: django_starter_production_traefik
    restart: unless-stopped
    depends_on: [django, nginx]
    environment:
      DOMAIN: ${DOMAIN:?Set DOMAIN in the server's .env}
    command:
      - --providers.file.filename=/etc/traefik/dynamic.yml
      - --entrypoints.web.address=:80
      - --entrypoints.web.http.redirections.entrypoint.to=web-secure
      - --entrypoints.web.http.redirections.entrypoint.scheme=https
      - --entrypoints.web-secure.address=:443
      - --certificatesresolvers.letsencrypt.acme.email=${ACME_EMAIL:?Set ACME_EMAIL in the server's .env}
      - --certificatesresolvers.letsencrypt.acme.storage=/etc/traefik/acme/acme.json
      - --certificatesresolvers.letsencrypt.acme.httpchallenge.entrypoint=web
    volumes:
      - production_traefik:/etc/traefik/acme     # keep certificates across restarts (rate limits!)
    ports:
      - "0.0.0.0:80:80"
      - "0.0.0.0:443:443"

  nginx:
    build:
      context: .
      dockerfile: ./compose/production/nginx/Dockerfile
    image: django_starter_production_nginx
    restart: unless-stopped
    volumes:
      - production_django_media:/usr/share/nginx/media:ro
```

| Syntax | Meaning |
|--------|---------|
| `${DOMAIN:?msg}` | Required: compose stops with `msg` if it's unset. (`${X:-default}` = fallback) |
| `$${POSTGRES_USER}` | `$$` = a literal `$`, so the *container's* shell expands it, not compose |
| Only traefik has `ports:` | Everything else is reachable only on the compose network |

---

## 6. Try it on your laptop

```bash
mkdir -p .envs/.production
cp .envs/.production.example/.django   .envs/.production/.django     # fill: secret key, hosts=example.test …
cp .envs/.production.example/.postgres .envs/.production/.postgres   # fill: password
printf 'DOMAIN=example.test\nACME_EMAIL=me@example.test\n' > .env

export COMPOSE_FILE=docker-compose.production.yml
docker compose build
docker compose run --rm django python manage.py migrate
docker compose up -d
docker compose run --rm django python manage.py check --deploy

curl -sI  --resolve example.test:80:127.0.0.1  http://example.test/                    # 301 → https
curl -skI --resolve example.test:443:127.0.0.1 https://example.test/static/admin/css/base.css   # 200, cache-control immutable
docker compose exec django whoami                                                       # django
docker compose down          # add -v to also delete the test volumes
```

No real certificate locally: Let's Encrypt can't reach your laptop, so Traefik serves its default self-signed one. That's why `curl -k` is needed.

## 7. Pitfalls I hit

| Symptom | Cause → fix |
|---------|-------------|
| `compilemessages`: "This script should be run from the Django Git checkout or your project…" | No locale dir → `LOCALE_PATHS` + `locale/.gitkeep` |
| gunicorn: `Permission denied: '/app/.gunicorn'` | gunicorn 27 control socket → `--no-control-socket` |
| `ImproperlyConfigured` during `docker build` | Production settings need env vars → throwaway values in the `RUN` |
| Upload fails: `Permission denied` on media | Volume created before the folder was `chown`ed → `docker volume rm` it (if empty) |
| Static 404 / template `ValueError: Missing staticfiles manifest entry` | A wrong `{% static %}` path; build-time collectstatic shows it |

Next: [Phase 8 — publish the images to GHCR](./09_ghcr_registry.md).
