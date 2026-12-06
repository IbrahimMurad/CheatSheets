"""The Celery app. Workers start it with: celery -A config worker."""

import os

from celery import Celery

# Same default as manage.py; the containers set DJANGO_SETTINGS_MODULE anyway.
os.environ.setdefault("DJANGO_SETTINGS_MODULE", "config.settings.local")

app = Celery("@@SLUG@@")
# Every CELERY_* Django setting configures Celery (CELERY_BROKER_URL → broker_url).
app.config_from_object("django.conf:settings", namespace="CELERY")
# Finds tasks.py in every installed app.
app.autodiscover_tasks()
