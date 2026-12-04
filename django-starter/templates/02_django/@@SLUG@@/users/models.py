from django.contrib.auth.models import AbstractUser


class User(AbstractUser):
    """Custom user from day one: fields can be added later without pain."""
