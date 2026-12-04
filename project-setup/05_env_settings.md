# Phase 4 — Env Files + Settings from the Environment

Goal: the **same code** runs on my laptop, in CI and on the server; only **environment variables** differ.
No secret is ever committed, and a missing production value stops the app at startup instead of failing quietly.

Files produced: `.envs/.local/{.django,.postgres}`, `.envs/.production.example/{.django,.postgres}`,
settings reading `env(...)` via **django-environ**.

> Tested with django-environ 0.14 and Django 6.1. Reference: [django_cheat_sheet.md §16](../django_cheat_sheet.md#16-environment-variables-and-settings).

---

## 0. The idea (12-factor config)

```
                  code (same everywhere)
                          │
        reads os.environ via env("DJANGO_SECRET_KEY")
                          │
     ┌────────────────────┼─────────────────────┐
  laptop (Docker)       CI                   server
  .envs/.local/*     workflow `env:`      .envs/.production/*
  committed,         + defaults in        gitignored,
  fake values        test.py              real secrets
```

Who puts the variables into `os.environ`? **Not Django.** `docker compose` does it (`env_file:` in Phase 5).
Django only *reads* them. So I never call `environ.Env.read_env()`: one less place where values hide.

---

## 1. The `.envs/` layout

```
.envs/
├── .local/                    ✅ committed: dev-only values, useless to an attacker
│   ├── .django
│   ├── .postgres
│   └── .django.secrets        ❌ gitignored, optional: real keys I need locally (OAuth…)
├── .production.example/       ✅ committed: the TEMPLATE, secrets left empty
│   ├── .django
│   └── .postgres
└── .production/               ❌ gitignored: lives only on the server
    ├── .django
    └── .postgres
```

One file per **service**: `.postgres` is read by both the `postgres` and `django` containers (same credentials),
`.django` only by `django`. The `.gitignore` from Phase 1 already covers `.envs/.production/` and `*.secrets`.

`.envs/.local/.django`
```bash
# Local development only: safe to commit, never used on a server.
# Real local secrets (OAuth keys…) go in .envs/.local/.django.secrets (gitignored).
DJANGO_TIME_ZONE=Africa/Cairo
```

`.envs/.local/.postgres`
```bash
# Local development only: safe to commit.
POSTGRES_HOST=postgres          # the compose service name = its hostname
POSTGRES_PORT=5432
POSTGRES_DB=django_starter
POSTGRES_USER=django_starter
POSTGRES_PASSWORD=local-dev-password
```

`.envs/.production.example/.django`
```bash
# Template: copy to .envs/.production/.django on the server (gitignored) and fill in.
DJANGO_SETTINGS_MODULE=config.settings.production
# python -c "import secrets; print(secrets.token_urlsafe(50))"
DJANGO_SECRET_KEY=
DJANGO_ALLOWED_HOSTS=example.com
DJANGO_CSRF_TRUSTED_ORIGINS=https://example.com
DJANGO_ADMIN_URL=admin-change-this/
DJANGO_TIME_ZONE=Africa/Cairo
DJANGO_DEFAULT_FROM_EMAIL=noreply@example.com
# SMTP provider (Mailgun, Brevo, SES…)
DJANGO_EMAIL_HOST=smtp.example.com
DJANGO_EMAIL_PORT=587
DJANGO_EMAIL_USER=
DJANGO_EMAIL_PASSWORD=
# Gunicorn (Phase 7). Each worker ≈ 75 MB: 2 on a 1 GB server.
GUNICORN_WORKERS=2
```

`.envs/.production.example/.postgres`
```bash
# Template: copy to .envs/.production/.postgres on the server (gitignored) and fill in.
POSTGRES_HOST=postgres
POSTGRES_PORT=5432
POSTGRES_DB=django_starter
# Not "postgres": the backup scripts refuse to run as the superuser.
POSTGRES_USER=django_starter
# Letters and digits only: it ends up inside DATABASE_URL.
POSTGRES_PASSWORD=
```

🧠 env-file syntax: `KEY=value`, no spaces around `=`, no `export`. Leave values unquoted: compose strips quotes,
but `docker run --env-file` keeps them as part of the value. Put comments on their own line.

---

## 2. django-environ in the settings

```bash
uv add django-environ
```

**Rule:** `base.py` reads only values that have a safe default. Each environment decides the rest:

| Setting | `base.py` | `local.py` | `test.py` | `production.py` |
|---------|-----------|------------|-----------|-----------------|
| `SECRET_KEY` | — | env, insecure default | env, insecure default | **env, required** |
| `DATABASES` | — | `DATABASE_URL`, default SQLite | `DATABASE_URL`, default SQLite in memory | **`DATABASE_URL`, required** |
| `DEBUG` | `env.bool(…, default=False)` | `True` | (False) | (False) |
| `ALLOWED_HOSTS` | `[]` | localhost | (test client is allowed) | **env list, required** |
| `MAILERS` | console | (console) | locmem | **SMTP from env** |

`base.py` (additions)
```python
from typing import Any

import environ

env = environ.Env()          # reads os.environ; Docker compose fills it

DEBUG = env.bool("DJANGO_DEBUG", default=False)
TIME_ZONE = env("DJANGO_TIME_ZONE", default="UTC")
ADMIN_URL = env("DJANGO_ADMIN_URL", default="admin/")
# delete the DATABASES block: each environment defines its own

# Django 6.1: email is configured with MAILERS (EMAIL_BACKEND & co. are deprecated).
# Typed so the other settings files can add OPTIONS without mypy complaining.
MAILERS: dict[str, dict[str, Any]] = {
    "default": {"BACKEND": "django.core.mail.backends.console.EmailBackend"},
}
```

`config/urls.py`: the admin path comes from the setting:
```python
from django.conf import settings
from django.contrib import admin
from django.urls import path

urlpatterns = [
    path(settings.ADMIN_URL, admin.site.urls),
]
```

`local.py`
```python
"""Settings for my laptop. Never used on a server."""

from .base import *  # noqa: F403
from .base import BASE_DIR
from .base import env

DEBUG = True
SECRET_KEY = env("DJANGO_SECRET_KEY", default="django-insecure-local-only-change-me")
ALLOWED_HOSTS = ["localhost", "127.0.0.1", "0.0.0.0"]  # noqa: S104

# Postgres in Docker (DATABASE_URL is built by the entrypoint, Phase 5);
# SQLite when running `uv run` on the host without it.
DATABASES = {
    "default": env.db("DATABASE_URL", default=f"sqlite:///{BASE_DIR / 'db.sqlite3'}"),
}
```

`test.py`
```python
"""Settings for pytest: fast and isolated."""

from .base import *  # noqa: F403
from .base import env

SECRET_KEY = env("DJANGO_SECRET_KEY", default="django-insecure-test-only")

# CI and Docker set DATABASE_URL (Postgres); plain `uv run pytest` uses SQLite.
DATABASES = {"default": env.db("DATABASE_URL", default="sqlite://:memory:")}

PASSWORD_HASHERS = ["django.contrib.auth.hashers.MD5PasswordHasher"]

# Emails go to an in-memory outbox (pytest-django: `mailoutbox` fixture).
MAILERS = {"default": {"BACKEND": "django.core.mail.backends.locmem.EmailBackend"}}
```

`production.py`
```python
"""Settings for the server. Every secret comes from the environment."""

from .base import *  # noqa: F403
from .base import env

# No defaults: a missing variable stops the app at startup (ImproperlyConfigured)
# instead of running with a guessable key or the wrong database.
SECRET_KEY = env("DJANGO_SECRET_KEY")
ALLOWED_HOSTS = env.list("DJANGO_ALLOWED_HOSTS")
CSRF_TRUSTED_ORIGINS = env.list("DJANGO_CSRF_TRUSTED_ORIGINS", default=[])

DATABASES = {"default": env.db("DATABASE_URL")}
DATABASES["default"]["CONN_MAX_AGE"] = env.int("CONN_MAX_AGE", default=60)
DATABASES["default"]["CONN_HEALTH_CHECKS"] = True

# HTTPS: TLS ends at Traefik (Phase 7), which tells Django through this header.
SECURE_PROXY_SSL_HEADER = ("HTTP_X_FORWARDED_PROTO", "https")
SECURE_SSL_REDIRECT = env.bool("DJANGO_SECURE_SSL_REDIRECT", default=True)
SESSION_COOKIE_SECURE = True
CSRF_COOKIE_SECURE = True
# Start low (60 s); raise to 31536000 once HTTPS is known to work everywhere.
SECURE_HSTS_SECONDS = env.int("DJANGO_SECURE_HSTS_SECONDS", default=60)
SECURE_HSTS_INCLUDE_SUBDOMAINS = True
SECURE_HSTS_PRELOAD = True
SECURE_CONTENT_TYPE_NOSNIFF = True

# Email: Django 6.1 MAILERS (replaces EMAIL_BACKEND / EMAIL_HOST / …)
DEFAULT_FROM_EMAIL = env("DJANGO_DEFAULT_FROM_EMAIL", default="noreply@example.com")
SERVER_EMAIL = DEFAULT_FROM_EMAIL
MAILERS = {
    "default": {
        "BACKEND": "django.core.mail.backends.smtp.EmailBackend",
        "OPTIONS": {
            "host": env("DJANGO_EMAIL_HOST"),
            "port": env.int("DJANGO_EMAIL_PORT", default=587),
            "username": env("DJANGO_EMAIL_USER", default=""),
            "password": env("DJANGO_EMAIL_PASSWORD", default=""),
            "use_tls": True,
        },
    },
}

# Logging: everything to stdout → `docker compose logs`
LOGGING = {
    "version": 1,
    "disable_existing_loggers": False,
    "formatters": {"verbose": {"format": "%(levelname)s %(asctime)s %(name)s %(message)s"}},
    "handlers": {"console": {"class": "logging.StreamHandler", "formatter": "verbose"}},
    "root": {"level": "INFO", "handlers": ["console"]},
}
```

🧠 **Traps I hit while testing this on Django 6.1**
- Setting `EMAIL_BACKEND` while `MAILERS` exists → `ImproperlyConfigured: Deprecated email settings are not allowed when MAILERS is defined`. Use `MAILERS` everywhere.
- `check --deploy` **errors** (`mail.E001`) if production uses the console backend: email has to be real in production.
- A settings crash also breaks **mypy** (`Error constructing plugin instance of NewSemanalDjangoPlugin`), because django-stubs imports the test settings. Fix the settings and mypy recovers.

🧠 **`DATABASE_URL`**: one string instead of a 6-key dict:
`postgres://USER:PASSWORD@HOST:PORT/NAME` → `env.db()` turns it into `DATABASES["default"]`.
Where does it come from? The Docker entrypoint (Phase 5) **builds** it from the `POSTGRES_*` variables, so the
password is written once, in `.postgres`. That's also why the password must be URL-safe (letters + digits).

---

## 3. Server-only file: `.env` at the repo root

Different from `.envs/`: `docker compose` itself reads `./.env` for **variable substitution inside compose files**
(`${IMAGE_TAG}`, `COMPOSE_FILE`). Not passed into containers. Used from Phase 8; already gitignored.

---

## ✅ Done when

```bash
uv run python manage.py check                                        # local: no issues
uv run pytest                                                        # passes on SQLite
uv run python manage.py check --settings=config.settings.production
#   → ImproperlyConfigured: Set the DJANGO_SECRET_KEY environment variable   (correct!)

DJANGO_SECRET_KEY=$(python -c "import secrets; print(secrets.token_urlsafe(50))") \
DJANGO_ALLOWED_HOSTS=example.com DATABASE_URL=sqlite:////tmp/x.db DJANGO_EMAIL_HOST=smtp.example.com \
  uv run python manage.py check --deploy --settings=config.settings.production   # → no issues
uv run pre-commit run --all-files                                    # all pass (mypy included)
git status --short .envs                                             # only .local/ and .production.example/
```

```bash
git add . && git commit -m "feat: settings from environment variables (django-environ)"
```
