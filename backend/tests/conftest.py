"""Изолированная SQLite-база и TestClient для API-тестов."""

from collections.abc import Iterator

import pytest
from fastapi.testclient import TestClient
from sqlalchemy import create_engine, event
from sqlalchemy.orm import sessionmaker
from sqlalchemy.pool import StaticPool

from app.database.session import get_db
from app.main import app
from app.models import Base


@pytest.fixture()
def client() -> Iterator[TestClient]:
    """Каждый тест получает отдельную SQLite in-memory базу."""
    engine = create_engine(
        "sqlite://",
        connect_args={"check_same_thread": False},
        poolclass=StaticPool,
    )

    @event.listens_for(engine, "connect")
    def enable_sqlite_foreign_keys(dbapi_connection, _connection_record) -> None:
        cursor = dbapi_connection.cursor()
        cursor.execute("PRAGMA foreign_keys=ON")
        cursor.close()

    TestingSessionLocal = sessionmaker(
        bind=engine,
        autoflush=False,
        expire_on_commit=False,
    )
    Base.metadata.create_all(bind=engine)

    def override_get_db():
        with TestingSessionLocal() as db:
            yield db

    app.dependency_overrides[get_db] = override_get_db
    try:
        with TestClient(app) as test_client:
            yield test_client
    finally:
        app.dependency_overrides.clear()
        Base.metadata.drop_all(bind=engine)
        engine.dispose()


@pytest.fixture()
def register_account(client: TestClient):
    """Создаёт тестового пользователя и возвращает Bearer-заголовок."""

    def _register(login: str) -> dict[str, str]:
        response = client.post(
            "/auth/register",
            json={"login": login, "password": "TestPass123!"},
        )
        assert response.status_code == 201, response.text
        token = response.json()["access_token"]
        return {"Authorization": f"Bearer {token}"}

    return _register


@pytest.fixture()
def create_car(client: TestClient):
    """Создаёт автомобиль для переданного аккаунта."""

    def _create(headers: dict[str, str], **overrides):
        payload = {
            "brand": "BMW",
            "model": "320i",
            "year": 2015,
            "mileage": 100000,
            "engine_type": "Бензиновый",
            "fuel_type": "АИ-95",
            "registration_number": "А123ВС161",
        }
        payload.update(overrides)
        response = client.post("/cars", json=payload, headers=headers)
        assert response.status_code == 201, response.text
        return response.json()

    return _create


@pytest.fixture()
def create_maintenance(client: TestClient):
    """Создаёт запись обслуживания для заданного автомобиля."""

    def _create(headers: dict[str, str], car_id: int, **overrides):
        payload = {
            "service_date": "2026-03-10",
            "mileage": 101000,
            "record_type": "ТО",
            "description": "Плановое техническое обслуживание",
            "cost": "12500.00",
            "parts": [
                {
                    "name": "Масляный фильтр",
                    "part_number": "FILTER-OIL",
                    "quantity": "1.00",
                    "unit_price": "900.00",
                }
            ],
        }
        payload.update(overrides)
        response = client.post(
            f"/cars/{car_id}/maintenance",
            json=payload,
            headers=headers,
        )
        assert response.status_code == 201, response.text
        return response.json()

    return _create
