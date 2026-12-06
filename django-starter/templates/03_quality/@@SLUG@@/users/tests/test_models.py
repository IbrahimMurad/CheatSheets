import pytest

from @@SLUG@@.users.models import User

from .factories import UserFactory

pytestmark = pytest.mark.django_db


def test_user_is_custom_model(django_user_model):
    assert django_user_model is User


def test_factory_creates_user_with_usable_password():
    user = UserFactory()
    assert user.pk is not None
    assert user.check_password("password")
