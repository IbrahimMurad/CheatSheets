# Add-ons — Redis & Celery (only when a project needs them)

The base template (Phases 0–9) has no Redis and no Celery. Add them when the project needs:
- **Cache**: expensive queries or pages, rate limiting.
- **Background jobs**: sending emails, calling slow APIs, generating files. The user shouldn't wait for these.
- **Periodic jobs**: nightly cleanup, reminders.

> Verified on the template:
> - Local: cache set/get; a task sent from the django container runs on the worker; beat starts; flower answers 200.
> - The worker reloads when code changes.
> - Production image: the worker runs a task as `django`.
> - Tests run eagerly without Redis; pre-commit is clean.
>
> Reference: [redis.md](../redis.md)

---

## 0. The picture

```
django ──.delay()──▶ redis (broker: a queue of messages) ──▶ celeryworker ──▶ runs the task
                        ▲                                       (same image as django,
celerybeat ── every N ──┘                                        different command)
flower :5555 ── watches workers (local only)
```

**One image, many commands**: the worker and beat services are the django service with `<<: *django` and another `command:`. No new Dockerfile.

> **Not sure you need Celery?** Django 6 has a built-in Tasks framework (`django.tasks`, `@task`, `.enqueue()`). Django provides the API but **no worker**: you plug in a backend (e.g. the third-party `django-tasks` database backend + its worker command). That's fine for a few simple jobs, with no Redis. Choose Celery for retries, periodic schedules, routing and monitoring.

---

## 1. Dependencies

```bash
uv add "celery[redis]" flower      # [redis] also brings redis-py, which Django's cache backend needs
uv add --dev watchfiles            # restart the local worker when code changes
```

## 2. `config/celery_app.py` + `config/__init__.py`

```python
"""The Celery app. Workers start it with: celery -A config worker."""

import os

from celery import Celery

os.environ.setdefault("DJANGO_SETTINGS_MODULE", "config.settings.local")

app = Celery("django_starter")
# Every CELERY_* Django setting configures Celery (CELERY_BROKER_URL → broker_url).
app.config_from_object("django.conf:settings", namespace="CELERY")
# Finds tasks.py in every installed app.
app.autodiscover_tasks()
```

```python
# config/__init__.py: load Celery with Django, so @shared_task binds to this app.
from .celery_app import app as celery_app

__all__ = ("celery_app",)
```

## 3. Settings

`base.py` (end of file):

```python
# Redis: cache + Celery broker
REDIS_URL = env("REDIS_URL", default="redis://redis:6379/0")   # "redis" = the compose service name

CACHES = {
    "default": {
        "BACKEND": "django.core.cache.backends.redis.RedisCache",   # built in, no django-redis needed
        "LOCATION": REDIS_URL,
    },
}

CELERY_BROKER_URL = REDIS_URL
CELERY_RESULT_BACKEND = REDIS_URL
CELERY_TIMEZONE = TIME_ZONE
CELERY_TASK_TIME_LIMIT = 5 * 60            # hard kill after 5 min
CELERY_TASK_SOFT_TIME_LIMIT = 60           # SoftTimeLimitExceeded raised inside the task
CELERY_WORKER_HIJACK_ROOT_LOGGER = False   # keep Django's LOGGING
CELERY_BEAT_SCHEDULE: dict[str, dict[str, Any]] = {
    # "clear-sessions": {"task": "django_starter.users.tasks.clear_sessions", "schedule": 24 * 60 * 60},
}
```

`test.py`. Tests (and CI) need no Redis:

```python
CACHES = {"default": {"BACKEND": "django.core.cache.backends.locmem.LocMemCache"}}
CELERY_TASK_ALWAYS_EAGER = True        # .delay() runs the task right away, in-process
CELERY_TASK_EAGER_PROPAGATES = True    # …and its exceptions fail the test
```

> Schedules in settings = reviewed in PRs, in git. Want to edit them in the admin instead? `django-celery-beat` (+ `--scheduler django_celery_beat.schedulers:DatabaseScheduler`).

## 4. A task + its test

```python
# <app>/tasks.py
from celery import shared_task
from django.contrib.auth import get_user_model


@shared_task
def count_users() -> int:
    return get_user_model().objects.count()
```

```python
# <app>/tests/test_tasks.py
@pytest.mark.django_db
def test_count_users() -> None:
    UserFactory.create_batch(2)
    assert count_users.delay().get() == 2  # eager in tests
```

Calling it: `count_users.delay()` or `count_users.apply_async(countdown=60)`.

| Task rule | Why |
|-----------|-----|
| Pass **IDs**, not model instances | Arguments are JSON. The object may change before the worker runs |
| Make tasks **idempotent** | A task can run twice (retry, worker crash). Running again must be harmless |
| `transaction.on_commit(lambda: task.delay(obj.id))` | Otherwise the worker may look for a row not committed yet |
| `@shared_task(autoretry_for=(RequestException,), retry_backoff=True, max_retries=5)` | Retries for flaky external calls |

## 5. Local compose (`docker-compose.local.yml`)

```yaml
volumes:
  django_starter_local_redis_data: {}

services:
  django: &django            # ← add the anchor
    ...
    depends_on:
      ...
      redis:
        condition: service_started

  redis:
    image: docker.io/redis:8
    container_name: django_starter_local_redis
    volumes:
      - django_starter_local_redis_data:/data

  celeryworker:
    <<: *django
    container_name: django_starter_local_celeryworker
    ports: []                  # drop django's 8000
    command: watchfiles --filter python "celery -A config worker -l info" django_starter config

  celerybeat:
    <<: *django
    container_name: django_starter_local_celerybeat
    ports: []
    command: celery -A config beat -l info --schedule /tmp/celerybeat-schedule

  flower:
    <<: *django
    container_name: django_starter_local_flower
    ports:
      - "5555:5555"
    command: celery -A config flower --port=5555
    profiles: [flower]         # only with: docker compose --profile flower up
```

`--schedule /tmp/…`: beat writes its state file outside the bind-mounted code, so no stray file in the repo.

## 6. Production compose (`docker-compose.production.yml`)

```yaml
volumes:
  production_redis_data: {}

services:
  django: &django
    ...
    depends_on:
      postgres: { condition: service_healthy }
      redis: { condition: service_started }

  redis:
    image: docker.io/redis:8
    restart: unless-stopped
    volumes:
      - production_redis_data:/data

  celeryworker:
    <<: *django
    command: celery -A config worker -l info --concurrency 2

  celerybeat:
    <<: *django
    # Exactly ONE beat, or every periodic task runs twice.
    command: celery -A config beat -l info --schedule /tmp/celerybeat-schedule
```

And in `docker-compose.ghcr.yml`, the new services use the **django** image (otherwise they keep `build:` and try to build on the server):

```yaml
  celeryworker:
    <<: *ghcr
    image: ghcr.io/ibrahimmurad/django_starter-django:${IMAGE_TAG:-latest}
  celerybeat:
    <<: *ghcr
    image: ghcr.io/ibrahimmurad/django_starter-django:${IMAGE_TAG:-latest}
```

Check: `IMAGE_TAG=x docker compose -f docker-compose.production.yml -f docker-compose.ghcr.yml config --images`. Every image is a ghcr one, except `redis:8`.

No changes to CI or the build workflow: same image, and tests are eager.

| Production note | |
|-----------------|-|
| Memory | A worker with `--concurrency 2` ≈ 2 × gunicorn worker. On 1 GB: concurrency 1–2 |
| Redis is not exposed | No `ports:`: only reachable inside the compose network. Never publish 6379 |
| Flower in production | Leave it out, or route it via Traefik behind `basicAuth` + `ipAllowList` |
| Deploy | Nothing new: `up -d` restarts the worker/beat with the new image |

## 7. Commands

```bash
docker compose logs -f celeryworker
docker compose exec celeryworker celery -A config inspect ping        # workers alive?
docker compose exec celeryworker celery -A config inspect active      # running now
docker compose exec celeryworker celery -A config inspect registered  # known task names
docker compose exec celeryworker celery -A config purge               # ⚠️ drop all queued tasks
docker compose exec redis redis-cli ping                              # PONG
docker compose exec redis redis-cli llen celery                       # queued messages
docker compose run --rm django python manage.py shell -c "from django.core.cache import cache; cache.clear()"
```

| Symptom | Cause → fix |
|---------|-------------|
| `.delay()` hangs / `Connection refused` to redis | Redis not running, or `REDIS_URL` wrong (host = service name) |
| Task "received" never, worker idle | Task module not imported: file must be `tasks.py` in an installed app; check `inspect registered` |
| `NotRegistered` | The worker runs old code: restart it (production: deploy) |
| Periodic task runs twice | Two beat processes. Only one `celerybeat` service, never `worker -B` in production |
| Tests try to connect to Redis | `test.py` overrides missing (eager + locmem) |
