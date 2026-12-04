# ruff & mypy Cheat Sheet

**ruff** = linter + formatter (replaces flake8, isort, black, pyupgrade, bandit…). **mypy** = static type checker.
Config lives in `pyproject.toml`; see [project-setup Phase 3](./project-setup/04_quality_gates.md) for my full config.

---

## ruff: commands

| Command | What |
|---------|------|
| `uv run ruff format .` | format everything (black-compatible) |
| `uv run ruff format --check .` | CI: fail if anything would change |
| `uv run ruff format --diff .` | show what would change |
| `uv run ruff check .` | lint |
| `uv run ruff check --fix .` | lint + apply safe fixes |
| `uv run ruff check --fix --unsafe-fixes .` | also fixes that may change behaviour: review the diff! |
| `uv run ruff check --select I --fix .` | only sort imports |
| `uv run ruff check --statistics .` | count violations per rule (when adopting rules) |
| `uv run ruff check --watch` | re-lint on save |
| `uv run ruff rule S105` | explain a rule |
| `uv run ruff check --show-settings path.py` | the effective config for a file |

## ruff: silencing (most → least targeted)

```python
password = "x"  # noqa: S105            ← one line, one rule (preferred)
# ruff: noqa: E501                      ← first lines of a file: that rule, whole file
```
```toml
[tool.ruff.lint.per-file-ignores]       # by path pattern
"**/tests/**" = ["S101"]
"config/settings/*.py" = ["F405"]       # star-import names
```
- Always name the rule. A bare `# noqa` hides **everything**, including future real bugs.
- `RUF100` reports `noqa` comments that no longer silence anything.

## ruff: rule groups worth knowing

| Code | Source | Catches |
|------|--------|---------|
| `F` | pyflakes | unused imports/vars, undefined names |
| `E`/`W` | pycodestyle | style errors/warnings |
| `I` | isort | import order |
| `UP` | pyupgrade | old syntax (`Optional[X]` → `X \| None`) |
| `B` | bugbear | mutable default args, loop-variable closures… |
| `S` | bandit | hard-coded secrets, `eval`, `subprocess` shell=True |
| `DJ` | flake8-django | `null=True` on CharField, missing `__str__`, `fields = "__all__"` |
| `DTZ` | datetimez | `datetime.now()` without tz → use `django.utils.timezone.now()` |
| `T20` | print | `print()` left in code |
| `PTH` | use-pathlib | `os.path.join` → `Path / "x"` |
| `SIM` | simplify | needless `if/else`, nested `with` |
| `ERA` | eradicate | commented-out code |
| `PL` | pylint | complexity, magic numbers (noisy, add late) |

Adopting a new group on an existing project:
```bash
uv run ruff check --select DTZ --statistics .   # how bad is it?
uv run ruff check --select DTZ --fix .          # fix what's automatic, then add "DTZ" to select
```

---

## mypy: commands

| Command | What |
|---------|------|
| `uv run mypy django_starter config` | check these packages |
| `uv run mypy --strict path.py` | one file with every check on |
| `uv run mypy --show-error-codes …` | (default in recent mypy) codes for `# type: ignore[code]` |
| `uv run dmypy run -- django_starter` | daemon mode: much faster re-runs |

## mypy: silencing

```python
x = legacy_call()  # type: ignore[no-untyped-call]   ← always with the code
```
```toml
[[tool.mypy.overrides]]
module = ["some_untyped_lib.*"]
ignore_missing_imports = true
```
`warn_unused_ignores = true` (in my config) flags ignores that are no longer needed.

## Typing Django code (django-stubs)

```python
from django.db.models import QuerySet
from django.http import HttpRequest, HttpResponse


def article_list(request: HttpRequest) -> HttpResponse: ...

def published() -> QuerySet[Article]:
    return Article.objects.filter(status="published")

class Article(models.Model):
    title = models.CharField(max_length=200)        # typed as str automatically by the plugin
    author = models.ForeignKey(User, on_delete=models.CASCADE)  # author: User, author_id: int
```

| Error | Usual cause → fix |
|-------|-------------------|
| `Need type annotation for "X"` | empty list/dict: `X: list[str] = []` |
| `Item "None" of "X \| None" has no attribute` | narrow first: `if obj is not None:` / `assert obj` |
| `"UserFactory" has no attribute "pk"` | factory-boy typing: `follow_imports = "skip"` for `factory` |
| `Cannot determine type of "objects"` | plugin not loaded or wrong `django_settings_module` |
| `Module has no attribute` on a settings value | use `from django.conf import settings`, not `config.settings.base` |
| mypy is slow | `dmypy`, or check only changed packages locally (CI checks all) |

🧠 mypy only checks **annotated** functions by default; `check_untyped_defs = true` (my config) checks the bodies of the rest too.
Add annotations gradually: views, services and model methods first.
