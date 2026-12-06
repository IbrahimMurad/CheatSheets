# Phase 3 — Quality Gates (ruff, mypy, pytest, pre-commit)

Goal: every commit is formatted, linted and type-checked **automatically**, and tests run with one command.
The same checks run again in CI (Phase 6), so "works on my machine" = "passes on GitHub".

Files produced: `[dependency-groups]` + `[tool.*]` sections in `pyproject.toml`, `.pre-commit-config.yaml`, first tests.

> Tested with ruff 0.17, mypy 2.4, django-stubs 6.1, pytest 9.2, pre-commit 4.7.
> Tool reference: [uv](../uv_cheat_sheet.md) · [ruff & mypy](../ruff_mypy_cheat_sheet.md) · [pytest](../pytest_cheat_sheet.md) · [pre-commit](../pre_commit_cheat_sheet.md)

---

## 0. Which tool does what

| Tool | Question it answers | Fixes it? |
|------|---------------------|-----------|
| **ruff format** | Is the code laid out consistently? | ✅ rewrites |
| **ruff check** | Is there a likely bug / bad pattern / unsorted import? | ✅ many with `--fix` |
| **mypy** (+ django-stubs) | Do the types line up (e.g. `None` passed where `str` is required)? | ❌ reports |
| **pytest** (+ pytest-django) | Does the code do what it should? | ❌ reports |
| **coverage** | Which lines did the tests never run? | ❌ reports |
| **pre-commit** | Runs the first three on every `git commit` | — |

---

## 1. Dev dependencies

```bash
uv add --dev ruff mypy "django-stubs[compatible-mypy]" \
             pytest pytest-django coverage factory-boy pre-commit
```

🧠 `--dev` → goes to `[dependency-groups] dev`, not `[project] dependencies`.
`uv sync` installs both; the production image runs `uv sync --no-dev` (Phase 7) and ships none of these.

---

## 2. Tool configuration in `pyproject.toml`

One file for all tools: no `setup.cfg`, `pytest.ini`, `mypy.ini`, `.coveragerc`.

```toml
# ==== ruff (linter + formatter) ====
[tool.ruff]
target-version = "py314"
line-length = 88
extend-exclude = ["*/migrations/*.py", "staticfiles/*"]

[tool.ruff.lint]
select = [
    "F",    # pyflakes: unused imports/variables, undefined names
    "E",    # pycodestyle errors
    "W",    # pycodestyle warnings
    "I",    # isort: import order
    "N",    # pep8 naming
    "UP",   # pyupgrade: modern syntax for target-version
    "B",    # bugbear: likely bugs
    "S",    # bandit: security
    "DJ",   # django-specific
    "DTZ",  # naive datetimes
    "T20",  # print() left behind
    "C4",   # comprehensions
    "SIM",  # simplify
    "PTH",  # pathlib over os.path
    "RUF",  # ruff's own rules
]
ignore = [
    "RUF012",  # mutable class attrs need ClassVar: noisy with Django Meta/admin
]

[tool.ruff.lint.per-file-ignores]
"**/tests/**" = ["S101", "S106"]  # assert + hard-coded passwords are fine in tests
"conftest.py" = ["S101"]

[tool.ruff.lint.isort]
force-single-line = true          # one import per line → smaller merge conflicts

# ==== mypy (type checker) ====
[tool.mypy]
python_version = "3.14"
check_untyped_defs = true
ignore_missing_imports = true
warn_unused_ignores = true
warn_redundant_casts = true
plugins = ["mypy_django_plugin.main"]

[[tool.mypy.overrides]]
module = "*.migrations.*"
ignore_errors = true

[[tool.mypy.overrides]]
# factory-boy's Factory() returns the model at runtime, but its typing says
# "a Factory". Treat it as untyped so UserFactory() is usable in tests.
module = ["factory", "factory.*"]
follow_imports = "skip"

[tool.django-stubs]
django_settings_module = "config.settings.test"

# ==== pytest ====
[tool.pytest.ini_options]
addopts = "--ds=config.settings.test --reuse-db"
python_files = ["tests.py", "test_*.py"]

# ==== coverage ====
[tool.coverage.run]
include = ["django_starter/**"]
omit = ["*/migrations/*", "*/tests/*"]

[tool.coverage.report]
fail_under = 90                    # build fails below 90%
show_missing = true
```

🧠 `select` is opt-in: ruff ships 800+ rules and enables only `E`+`F` by default. quiz_craft enables ~50 groups (cookiecutter's list);
this smaller set catches the bugs that matter without fighting Django. Add groups later; removing them later is harder.

---

## 3. First run: fix what the tools find

```bash
uv run ruff format .
uv run ruff check --fix .
uv run mypy django_starter config
```

What they found on the fresh Phase 2 project, and the fix:

| Tool says | Why | Fix |
|-----------|-----|-----|
| `E501 Line too long` in `base.py` | Django's long validator paths | first line of `base.py`: `# ruff: noqa: E501` (file-level, only that rule) |
| `Need type annotation for "ALLOWED_HOSTS"` | mypy can't type an empty list | `ALLOWED_HOSTS: list[str] = []` |
| `"UserFactory" has no attribute "pk"` | factory-boy typing | the `factory` override above |

---

## 4. Tests layout + first tests

One `tests/` **package** per app (replace the generated `tests.py`):

```
django_starter/users/tests/
├── __init__.py
├── factories.py      # how to build test objects
└── test_models.py
```

`factories.py`
```python
import factory

from django_starter.users.models import User


class UserFactory(factory.django.DjangoModelFactory[User]):
    username = factory.Sequence(lambda n: f"user{n}")
    email = factory.LazyAttribute(lambda o: f"{o.username}@example.com")
    password = factory.django.Password("password")

    class Meta:
        model = User
```

`test_models.py`
```python
import pytest

from django_starter.users.models import User

from .factories import UserFactory

pytestmark = pytest.mark.django_db       # every test in this file may use the DB


def test_user_is_custom_model(django_user_model):
    assert django_user_model is User


def test_factory_creates_user_with_usable_password():
    user = UserFactory()
    assert user.pk is not None
    assert user.check_password("password")
```

```bash
uv run pytest                                  # runs on SQLite for now; Postgres in Phase 5
uv run coverage run -m pytest && uv run coverage report
```

🧠 pytest-django creates a **separate test database** and wraps each test in a transaction that is rolled back,
so tests never see each other's data. `--reuse-db` keeps that DB between runs (faster); `--create-db` forces a fresh one.

---

## 5. pre-commit

`.pre-commit-config.yaml`
```yaml
# Runs on every `git commit` (after `uv run pre-commit install`) and in CI.
exclude: "/migrations/"

repos:
  # Generic file hygiene (versions pinned by `rev`).
  - repo: https://github.com/pre-commit/pre-commit-hooks
    rev: v6.0.0
    hooks:
      - id: trailing-whitespace
      - id: end-of-file-fixer
      - id: check-yaml
        args: [--unsafe]          # syntax only: allows compose tags like !reset
      - id: check-toml
      - id: check-json
      - id: check-merge-conflict
      - id: check-added-large-files
      - id: debug-statements
      - id: detect-private-key

  # Rewrites old Django idioms for the Django version in pyproject.toml.
  - repo: https://github.com/adamchainz/django-upgrade
    rev: "1.33.0"
    hooks:
      - id: django-upgrade
        args: [--target-version, auto]

  # ruff and mypy run from the project's own venv (`uv run`), so their
  # versions come from uv.lock: one source of truth, updated by Dependabot.
  - repo: local
    hooks:
      - id: ruff-check
        name: ruff check
        entry: uv run ruff check --fix --exit-non-zero-on-fix
        language: system
        types_or: [python, pyi]
      - id: ruff-format
        name: ruff format
        entry: uv run ruff format
        language: system
        types_or: [python, pyi]
      - id: mypy
        name: mypy
        entry: uv run mypy
        language: system
        types: [python]
        pass_filenames: false       # check the whole project, not only changed files
        args: [django_starter, config]
```

```bash
uv run pre-commit install           # writes .git/hooks/pre-commit (once per clone!)
uv run pre-commit run --all-files   # first full run
```

🧠 **Why `repo: local` for ruff/mypy?** quiz_craft has ruff **0.16.9** in `uv.lock` but **v0.15.0** in
`.pre-commit-config.yaml`: two versions, two rule sets, and "passes locally, fails in the hook". Running them
through `uv run` makes `uv.lock` the only version source. Generic hooks stay remote (they don't care about the project's venv).

🧠 **django-upgrade removed a line from `base.py`.** `DEFAULT_AUTO_FIELD = "django.db.models.BigAutoField"`
is Django's default since 6.0, so the setting is now noise. That's this hook's job: keep code idiomatic for the current Django.

🧠 A hook that **modifies** files fails the commit on purpose: review the change, `git add`, commit again.

---

## ✅ Done when

```bash
uv run pre-commit run --all-files   # all Passed
uv run pytest                       # 2 passed
uv run coverage report              # TOTAL ≥ 90%
git commit --allow-empty -m "test: hooks"   # you see the hooks run (then: git reset HEAD~1)
```

Commit:
```bash
git add . && git commit -m "chore: ruff, mypy, pytest and pre-commit"
```
