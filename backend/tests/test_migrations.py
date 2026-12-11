"""Проверяет миграцию старой схемы v1 до актуальной схемы и сохранение данных."""

import os
import sqlite3
import subprocess
import sys
from pathlib import Path


def test_v1_to_head_migration_preserves_existing_car(tmp_path: Path):
    backend_dir = Path(__file__).resolve().parents[1]
    database_path = tmp_path / "migration_test.db"

    # Минимальная cars-схема состояния v1: без updated_at и registration_number.
    with sqlite3.connect(database_path) as connection:
        connection.execute(
            "CREATE TABLE alembic_version (version_num VARCHAR(32) NOT NULL PRIMARY KEY)"
        )
        connection.execute(
            "INSERT INTO alembic_version(version_num) VALUES (?)",
            ("0001_initial",),
        )
        connection.execute(
            """
            CREATE TABLE cars (
                id INTEGER PRIMARY KEY,
                owner_id INTEGER NOT NULL,
                brand VARCHAR(80) NOT NULL,
                model VARCHAR(100) NOT NULL,
                year INTEGER NOT NULL,
                mileage INTEGER NOT NULL,
                engine_type VARCHAR(40) NOT NULL,
                fuel_type VARCHAR(40) NOT NULL,
                created_at DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP
            )
            """
        )
        connection.execute(
            """
            INSERT INTO cars
                (id, owner_id, brand, model, year, mileage, engine_type, fuel_type, created_at)
            VALUES (42, 7, 'BMW', '320i', 2015, 170000, 'Бензиновый', 'АИ-95', '2026-01-02 12:00:00')
            """
        )
        connection.commit()

    env = os.environ.copy()
    env["DATABASE_URL"] = f"sqlite:///{database_path.as_posix()}"
    env["SECRET_KEY"] = "migration-test-secret-only"
    env["PYTHONPATH"] = str(backend_dir) + os.pathsep + env.get("PYTHONPATH", "")

    result = subprocess.run(
        [sys.executable, "-m", "alembic", "-c", "alembic.ini", "upgrade", "head"],
        cwd=backend_dir,
        env=env,
        capture_output=True,
        text=True,
        check=False,
    )
    assert result.returncode == 0, f"Alembic migration failed:\n{result.stdout}\n{result.stderr}"

    with sqlite3.connect(database_path) as connection:
        columns = {
            row[1]
            for row in connection.execute("PRAGMA table_info(cars)").fetchall()
        }
        assert "updated_at" in columns
        assert "registration_number" in columns

        row = connection.execute(
            "SELECT id, brand, model, mileage, created_at, updated_at, registration_number FROM cars WHERE id = 42"
        ).fetchone()
        assert row is not None
        assert row[0:4] == (42, "BMW", "320i", 170000)
        assert row[4] == row[5]
        assert row[6] is None

        current_revision = connection.execute(
            "SELECT version_num FROM alembic_version"
        ).fetchone()[0]
        assert current_revision == "0003_car_registration_number"
