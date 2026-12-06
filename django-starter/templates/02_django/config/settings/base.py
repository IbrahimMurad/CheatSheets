# ruff: noqa: E501
"""Settings shared by every environment (local, test, production)."""

from pathlib import Path
from typing import Any

import environ

# Build paths inside the project like this: BASE_DIR / 'subdir'.
# config/settings/base.py → up 3 levels = repo root
BASE_DIR = Path(__file__).resolve().parent.parent.parent
APPS_DIR = BASE_DIR / "@@SLUG@@"

# Reads os.environ. Values come from .envs/* via docker compose `env_file:`.
env = environ.Env()


DEBUG = env.bool("DJANGO_DEBUG", default=False)

ALLOWED_HOSTS: list[str] = []


# Application definition

INSTALLED_APPS = [
    "django.contrib.admin",
    "django.contrib.auth",
    "django.contrib.contenttypes",
    "django.contrib.sessions",
    "django.contrib.messages",
    "django.contrib.staticfiles",
    # my apps
    "@@SLUG@@.users",
]

MIDDLEWARE = [
    "django.middleware.security.SecurityMiddleware",
    # >>> whitenoise
    "whitenoise.middleware.WhiteNoiseMiddleware",  # serves /static/ in production
    # <<< whitenoise
    "django.contrib.sessions.middleware.SessionMiddleware",
    "django.middleware.common.CommonMiddleware",
    "django.middleware.csrf.CsrfViewMiddleware",
    "django.contrib.auth.middleware.AuthenticationMiddleware",
    "django.contrib.messages.middleware.MessageMiddleware",
    "django.middleware.clickjacking.XFrameOptionsMiddleware",
]

ROOT_URLCONF = "config.urls"

TEMPLATES = [
    {
        "BACKEND": "django.template.backends.django.DjangoTemplates",
        "DIRS": [APPS_DIR / "templates"],
        "APP_DIRS": True,
        "OPTIONS": {
            "context_processors": [
                "django.template.context_processors.request",
                "django.contrib.auth.context_processors.auth",
                "django.contrib.messages.context_processors.messages",
            ],
        },
    },
]

WSGI_APPLICATION = "config.wsgi.application"


# Database: built from the POSTGRES_* variables, the same ones the postgres
# container reads (.envs/*/.postgres), so the password is written only once.
# Each environment decides whether Postgres is required (see local/test/production).
def postgres_database() -> dict[str, Any]:
    return {
        "ENGINE": "django.db.backends.postgresql",
        "HOST": env("POSTGRES_HOST"),
        "PORT": env.int("POSTGRES_PORT", default=5432),
        "NAME": env("POSTGRES_DB"),
        "USER": env("POSTGRES_USER"),
        "PASSWORD": env("POSTGRES_PASSWORD"),
    }


# Password validation
# https://docs.djangoproject.com/en/stable/ref/settings/#auth-password-validators

AUTH_PASSWORD_VALIDATORS = [
    {
        "NAME": "django.contrib.auth.password_validation.UserAttributeSimilarityValidator",
    },
    {
        "NAME": "django.contrib.auth.password_validation.MinimumLengthValidator",
    },
    {
        "NAME": "django.contrib.auth.password_validation.CommonPasswordValidator",
    },
    {
        "NAME": "django.contrib.auth.password_validation.NumericPasswordValidator",
    },
]


# Internationalization
# https://docs.djangoproject.com/en/stable/topics/i18n/

LANGUAGE_CODE = "en-us"

TIME_ZONE = env("DJANGO_TIME_ZONE", default="UTC")

USE_I18N = True

# Project-wide translations: `just manage makemessages -l ar` writes locale/ar/…
LOCALE_PATHS = [BASE_DIR / "locale"]

USE_TZ = True


# Static files (CSS, JavaScript, Images)
# https://docs.djangoproject.com/en/stable/howto/static-files/

STATIC_URL = "static/"
STATIC_ROOT = BASE_DIR / "staticfiles"  # collectstatic output (prod)
STATICFILES_DIRS = [APPS_DIR / "static"]  # project-wide static files

MEDIA_URL = "media/"
MEDIA_ROOT = APPS_DIR / "media"  # user uploads

AUTH_USER_MODEL = "users.User"


# Email
# https://docs.djangoproject.com/en/stable/topics/email/#topic-email-configuration

# Typed so local/test/production can override it with OPTIONS dicts.
MAILERS: dict[str, dict[str, Any]] = {
    "default": {
        "BACKEND": "django.core.mail.backends.console.EmailBackend",
    },
}

# Admin under a hard-to-guess path in production.
ADMIN_URL = env("DJANGO_ADMIN_URL", default="admin/")
# >>> celery


# Redis: cache + Celery broker (add-on)
# https://docs.djangoproject.com/en/stable/topics/cache/#redis

REDIS_URL = env("REDIS_URL", default="redis://redis:6379/0")

CACHES = {
    "default": {
        "BACKEND": "django.core.cache.backends.redis.RedisCache",
        "LOCATION": REDIS_URL,
    },
}

CELERY_BROKER_URL = REDIS_URL
CELERY_RESULT_BACKEND = REDIS_URL
CELERY_TIMEZONE = TIME_ZONE
CELERY_TASK_TIME_LIMIT = 5 * 60  # hard kill after 5 min
CELERY_TASK_SOFT_TIME_LIMIT = 60  # SoftTimeLimitExceeded raised inside the task
CELERY_WORKER_HIJACK_ROOT_LOGGER = False  # keep Django's LOGGING
# Periodic tasks, run by `celery beat` (one beat process only!).
CELERY_BEAT_SCHEDULE: dict[str, dict[str, Any]] = {
    # "clear-sessions": {"task": "@@SLUG@@.users.tasks.clear_sessions", "schedule": 24 * 60 * 60},
}
# <<< celery
