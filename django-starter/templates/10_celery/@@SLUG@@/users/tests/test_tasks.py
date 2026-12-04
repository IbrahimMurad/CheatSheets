import pytest

from @@SLUG@@.users.tasks import count_users
from @@SLUG@@.users.tests.factories import UserFactory


@pytest.mark.django_db
def test_count_users() -> None:
    UserFactory.create_batch(2)
    assert count_users.delay().get() == 2  # eager in tests: runs right here
