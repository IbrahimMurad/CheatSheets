# pytest (+ pytest-django, factory-boy, coverage) Cheat Sheet

Testing Django with pytest. Setup: [project-setup Phase 3](./project-setup/04_quality_gates.md).
Inside Docker: prefix with `just` → `just run pytest …` / or `docker compose run --rm django pytest …`.

---

## Running

| Command | What |
|---------|------|
| `uv run pytest` | all tests |
| `uv run pytest django_starter/users` | one app |
| `uv run pytest path/test_x.py::test_name` | one test |
| `uv run pytest -k "factory and not slow"` | by name expression |
| `uv run pytest -x` | stop at first failure |
| `uv run pytest --lf` / `--ff` | only last failures / failures first |
| `uv run pytest -q` / `-v` | quieter / verbose |
| `uv run pytest -s` | show `print()` output |
| `uv run pytest --pdb` | debugger at the failure |
| `uv run pytest --create-db` | rebuild the test DB (after model changes with `--reuse-db`) |
| `uv run pytest -n auto` | parallel (needs `pytest-xdist`) |
| `uv run pytest --durations=10` | slowest tests |

## Coverage

```bash
uv run coverage run -m pytest      # run tests while recording lines
uv run coverage report             # table + missing lines; fails below fail_under
uv run coverage html               # htmlcov/index.html: click through uncovered lines
```

---

## Writing tests

```python
import pytest
from django.urls import reverse

pytestmark = pytest.mark.django_db          # whole module may touch the DB


def test_plain(): ...                        # no DB needed? no marker needed

@pytest.mark.django_db
def test_one_with_db(): ...

@pytest.mark.parametrize(("value", "expected"), [("a", 1), ("bb", 2)])
def test_len(value, expected):
    assert len(value) == expected

def test_raises():
    with pytest.raises(ValueError, match="negative"):
        validate(-1)
```

## pytest-django fixtures (built-in)

| Fixture | Gives |
|---------|-------|
| `client` | Django test client (anonymous) |
| `admin_client` | client logged in as a superuser |
| `rf` | `RequestFactory` (call views directly) |
| `django_user_model` | `get_user_model()` |
| `settings` | change settings for one test; auto-restored |
| `mailoutbox` | list of sent emails |
| `django_assert_num_queries` | catch N+1 queries |
| `django_capture_on_commit_callbacks` | run `transaction.on_commit` hooks (Celery tasks!) |
| `transactional_db` | real commits (for code that needs them); slower |

```python
def test_dashboard_requires_login(client):
    response = client.get(reverse("dashboard"))
    assert response.status_code == 302

def test_dashboard(client, user):
    client.force_login(user)
    assert client.get(reverse("dashboard")).status_code == 200

def test_list_query_count(client, django_assert_num_queries):
    ArticleFactory.create_batch(5)
    with django_assert_num_queries(2):
        client.get(reverse("articles:list"))

def test_feature_flag(settings):
    settings.FEATURE_X = True

def test_sends_email(mailoutbox):
    send_welcome(user)
    assert mailoutbox[0].subject == "Welcome"
```

## Own fixtures: `conftest.py`

Fixtures in a `conftest.py` are visible to every test below that folder, no import needed.

```python
# django_starter/conftest.py
import pytest

from django_starter.users.tests.factories import UserFactory


@pytest.fixture
def user(db):            # `db` fixture = this fixture needs the database
    return UserFactory()
```

---

## factory-boy

```python
class ArticleFactory(factory.django.DjangoModelFactory[Article]):
    title = factory.Faker("sentence")
    author = factory.SubFactory(UserFactory)               # creates a related user
    slug = factory.LazyAttribute(lambda o: slugify(o.title))
    status = "draft"

    class Meta:
        model = Article

    class Params:                                          # named presets
        published = factory.Trait(status="published")
```

| Call | Result |
|------|--------|
| `ArticleFactory()` | saved to DB |
| `ArticleFactory.build()` | not saved (fast, no DB) |
| `ArticleFactory(title="X")` | override a field |
| `ArticleFactory(published=True)` | use a trait |
| `ArticleFactory.create_batch(5)` | five of them |
| `ArticleFactory(author__username="ali")` | set a field on the SubFactory |

---

## Freezing time

```python
from freezegun import freeze_time        # uv add --dev freezegun

@freeze_time("2026-01-01 09:00")
def test_morning_greeting(): ...
```

## Common failures

| Error | Fix |
|-------|-----|
| `Database access not allowed` | add `pytestmark = pytest.mark.django_db` or the `db` fixture |
| `ImproperlyConfigured: settings are not configured` | `--ds=config.settings.test` missing from `addopts` |
| Tests pass alone, fail together | shared state: a module-level object, cache, or `settings` changed without the fixture |
| Old schema after editing models | `--create-db` (because of `--reuse-db`) |
| `on_commit` callback never runs | `django_capture_on_commit_callbacks(execute=True)` |
