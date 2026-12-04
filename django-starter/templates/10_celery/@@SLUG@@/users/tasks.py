from celery import shared_task
from django.contrib.auth import get_user_model


@shared_task
def count_users() -> int:
    """An example task: `count_users.delay()` from a view, run by the worker."""
    return get_user_model().objects.count()
