# Phase 2 — Python + Django via uv

Goal: a Django project that runs on my laptop (SQLite for now), with the layout every later phase expects.

Files produced: `.python-version`, `pyproject.toml`, `uv.lock`, `manage.py`, `config/` (with a settings **package**),
`django_starter/` (where apps live), and a custom `users` app.

> Tested with uv 0.11, Python 3.14, Django 6.1.

---

## 1. Create the uv project

```bash
cd ~/code/django_starter
uv init --bare --python 3.14      # only pyproject.toml, no sample main.py/README
uv python pin 3.14                # writes .python-version (downloads Python if missing)
```

Then edit `pyproject.toml`:

```toml
[project]
name = "django-starter"
version = "0.1.0"
description = "My Django project template"
requires-python = "==3.14.*"      # an app runs on ONE Python minor, not ">=3.14"
dependencies = []
```

🧠 **Concepts**
- `.python-version` = which Python **uv** uses here. `requires-python` = which Pythons the project **accepts**. Keep them in step.
- No `[build-system]` table → uv treats this as an **application**: it installs the dependencies, not the project
  itself as a package. Right for Django; libraries are the ones that need a build system.
- Which Python? The newest one the ecosystem has caught up with (usually latest − 1 for a few months after a release).

---

## 2. Add Django

```bash
uv add "django>=6.1,<6.2"
```

What just happened:

| Created | What it is | Commit? |
|---------|------------|---------|
| `pyproject.toml` → `dependencies` | what I **asked for** (a range) | ✅ |
| `uv.lock` | what was **resolved**: exact versions + hashes of *every* package, Django's own deps included | ✅ |
| `.venv/` | the installed packages | ❌ (already in `.gitignore`) |

🧠 **Why a range, not `uv add django`?** Plain `uv add django` writes `django>=6.1.4`, which happily jumps to 7.0 on the
next `uv lock --upgrade`. `<6.2` means "feature releases only when I decide". Patch releases (6.1.5…) still come in.

`uv tree` shows what depends on what:
```
django-starter v0.1.0
└── django v6.1.4
    ├── asgiref v3.13.0
    └── sqlparse v0.6.1
```

---

## 3. Generate the project

```bash
uv run django-admin startproject config .     # "." = here, no extra nested folder
```

🧠 `uv run <cmd>` = sync `.venv` with `uv.lock`, then run `<cmd>` inside it. No `source .venv/bin/activate` needed, ever.
(For VS Code: select `.venv/bin/python` as the interpreter once.)

Why `config`? `startproject mysite` would create `mysite/settings.py`, mixing "project config" with "the product".
Naming it `config` (cookiecutter-django's convention) makes the split obvious: **`config/` = wiring, `django_starter/` = my code.**

---

## 4. Turn `settings.py` into a settings package

```bash
mkdir config/settings
mv config/settings.py config/settings/base.py
touch config/settings/__init__.py
```

| File | Used by | Key differences |
|------|---------|-----------------|
| `base.py` | everyone (imported by the others) | apps, middleware, templates, `DEBUG = False`, **no** `SECRET_KEY` |
| `local.py` | my laptop, `manage.py` | `DEBUG = True`, throwaway key, `localhost` |
| `test.py` | pytest (Phase 3) | fast password hasher |
| `production.py` | the server, `wsgi.py` | everything from the environment, crash if missing |

**`base.py`**: three edits:
```python
# was .parent.parent. The file is now one folder deeper.
BASE_DIR = Path(__file__).resolve().parent.parent.parent
APPS_DIR = BASE_DIR / "django_starter"

DEBUG = False                      # safe default; local.py turns it on
# delete the SECRET_KEY line

# at the end:
STATIC_ROOT = BASE_DIR / "staticfiles"       # where collectstatic copies files (prod)
STATICFILES_DIRS = [APPS_DIR / "static"]     # project-wide static files
MEDIA_URL = "media/"
MEDIA_ROOT = APPS_DIR / "media"              # user uploads
DEFAULT_AUTO_FIELD = "django.db.models.BigAutoField"
```
and in `TEMPLATES`: `"DIRS": [APPS_DIR / "templates"],`

**`local.py`**
```python
"""Settings for my laptop. Never used on a server."""

from .base import *  # noqa: F403

DEBUG = True
SECRET_KEY = "django-insecure-local-only-change-me"  # noqa: S105
ALLOWED_HOSTS = ["localhost", "127.0.0.1", "0.0.0.0"]  # noqa: S104
```

**`test.py`**
```python
"""Settings for pytest: fast and isolated."""

from .base import *  # noqa: F403

SECRET_KEY = "django-insecure-test-only"  # noqa: S105
PASSWORD_HASHERS = ["django.contrib.auth.hashers.MD5PasswordHasher"]  # real hashing is slow on purpose
```

**`production.py`** (Phase 4 replaces `os.environ` with django-environ + `DATABASE_URL`)
```python
"""Settings for the server. Every secret comes from the environment."""

import os

from .base import *  # noqa: F403

SECRET_KEY = os.environ["DJANGO_SECRET_KEY"]            # KeyError at startup if missing. Good!
ALLOWED_HOSTS = os.environ["DJANGO_ALLOWED_HOSTS"].split(",")
```

Point the entry files at the right default (each `setdefault` only applies if `DJANGO_SETTINGS_MODULE` isn't already set):

| File | Default |
|------|---------|
| `manage.py` | `"config.settings.local"` |
| `config/asgi.py` | `"config.settings.local"` |
| `config/wsgi.py` | `"config.settings.production"` (gunicorn on the server) |

🧠 `from .base import *` then override = "inheritance" for settings. The `# noqa` comments pre-silence the ruff
rules coming in Phase 3 (star import, hard-coded password, bind-all-interfaces).

---

## 5. The apps folder + a custom User (before the first `migrate`!)

```bash
mkdir -p django_starter/templates django_starter/static django_starter/users
touch django_starter/__init__.py django_starter/templates/.gitkeep django_starter/static/.gitkeep
uv run django-admin startapp users django_starter/users
rm django_starter/users/views.py
```

> ⚠️ **Order matters.** Create the app *before* adding it to `INSTALLED_APPS` / `AUTH_USER_MODEL`.
> Otherwise every `manage.py` command (even `startapp`) crashes on
> `AUTH_USER_MODEL refers to model 'users.User' that has not been installed`.
> `django-admin startapp` doesn't load the settings, so it works at any time.

`django_starter/users/apps.py`: full dotted path (same fix as quiz_craft's `just newapp`):
```python
class UsersConfig(AppConfig):
    name = "django_starter.users"
```

`django_starter/users/models.py`
```python
from django.contrib.auth.models import AbstractUser


class User(AbstractUser):
    """Custom user from day one: fields can be added later without pain."""
```

`django_starter/users/admin.py`
```python
from django.contrib import admin
from django.contrib.auth.admin import UserAdmin

from .models import User

admin.site.register(User, UserAdmin)
```

`base.py`:
```python
INSTALLED_APPS = [
    # … django.contrib.* …
    "django_starter.users",
]
AUTH_USER_MODEL = "users.User"     # "<app label>.<Model>", label = last part of the app name
```

🧠 **Why now?** Switching to a custom user *after* the first `migrate` means hand-rewriting migrations,
because every table that points at users already points at `auth.User`. An empty `class User(AbstractUser)` costs nothing today
(Django's docs recommend exactly this).

🧠 **Why `django_starter.users` and not just `users`?** cookiecutter-django adds `django_starter/` to `sys.path`
(the `sys.path.append` in quiz_craft's `manage.py`) so apps can be imported as `users`. Full dotted paths
need no hack, and `import users` can never clash with a PyPI package called `users`.

---

## 6. Run it

```bash
uv run python manage.py makemigrations users    # → users/migrations/0001_initial.py
uv run python manage.py migrate
uv run python manage.py createsuperuser
uv run python manage.py runserver               # http://localhost:8000 (rocket) and /admin
```

`db.sqlite3` is already in `.gitignore` (Phase 1). SQLite is temporary; Postgres arrives in Phase 5.

---

## 7. Commit

```bash
git switch -c phase-2-django
git add .
git status          # expect: .python-version pyproject.toml uv.lock manage.py config/ django_starter/ .gitignore
git commit -m "feat: Django project with uv, split settings, custom user"
git push            # then PR → merge (git_my_workflow.md §3)
```

---

## ✅ Done when

```bash
uv lock --check                                              # pyproject.toml and uv.lock agree
uv run python manage.py check                                # local
uv run python manage.py check --settings=config.settings.test
uv run python manage.py check --settings=config.settings.production   # → KeyError: 'DJANGO_SECRET_KEY'  (correct!)
DJANGO_SECRET_KEY=x DJANGO_ALLOWED_HOSTS=example.com \
  uv run python manage.py check --settings=config.settings.production # → no issues
uv run python manage.py showmigrations users                 # [X] 0001_initial
```

## Resulting tree

```
django_starter/
├── .python-version
├── pyproject.toml   uv.lock
├── manage.py
├── config/
│   ├── settings/{__init__, base, local, test, production}.py
│   ├── urls.py   asgi.py   wsgi.py
└── django_starter/
    ├── templates/   static/
    └── users/  (apps.py, models.py, admin.py, migrations/)
```

---

## uv cheat sheet (everyday)

| Command | What |
|---------|------|
| `uv sync` | make `.venv` match `uv.lock` exactly (after `git pull` or a fresh clone) |
| `uv add <pkg>` / `uv remove <pkg>` | change deps → updates pyproject + lock + venv |
| `uv add --dev <pkg>` | dev-only (tests, linters) → `[dependency-groups] dev` (Phase 3) |
| `uv run <cmd>` | run inside the venv (auto-syncs first) |
| `uv lock --upgrade-package django` | bump one package within its range |
| `uv lock --upgrade` | bump everything within ranges (Dependabot does this weekly) |
| `uv lock --check` / `uv sync --locked` | fail if the lock is stale (used in CI and Docker) |
| `uv tree` / `uv tree --outdated` | dependency tree / what has newer versions |
| `uv python list` | installed + downloadable Pythons |

Never `pip install` in a uv project: it changes `.venv` without touching `uv.lock`, so the next `uv sync` silently undoes it.
