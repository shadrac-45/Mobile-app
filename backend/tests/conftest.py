from collections.abc import Generator

import pytest
from fastapi.testclient import TestClient

from app.core.config import get_settings
from app.main import create_app


@pytest.fixture
def client() -> Generator[TestClient, None, None]:
    app = create_app(get_settings())
    with TestClient(app) as test_client:
        yield test_client
