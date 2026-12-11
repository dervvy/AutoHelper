from datetime import date
from decimal import Decimal

from sqlalchemy import select

from app.core.security import hash_password
from app.database.session import SessionLocal
from app.models import Car, MaintenancePart, MaintenanceRecord, User

DEMO_USERS = [
    {"login": "student1", "password": "Auto12345!"},
    {"login": "student2", "password": "Auto67890!"},
]


def add_demo_data(db, user: User, cars_data: list[dict]) -> None:
    if db.scalar(select(Car.id).where(Car.owner_id == user.id)) is not None:
        return

    cars: list[Car] = []
    for item in cars_data:
        car = Car(owner_id=user.id, **item)
        db.add(car)
        cars.append(car)
    db.flush()

    # Первые два автомобиля получают историю, третий намеренно остаётся без записей.
    first = MaintenanceRecord(
        car_id=cars[0].id,
        service_date=date(2026, 3, 10),
        mileage=max(0, cars[0].mileage - 10000),
        record_type="ТО",
        description="Плановое техническое обслуживание",
        cost=Decimal("12500.00"),
        parts=[
            MaintenancePart(
                name="Моторное масло 5W-30",
                part_number="OIL-5W30",
                quantity=Decimal("5.00"),
                unit_price=Decimal("1500.00"),
            ),
            MaintenancePart(
                name="Масляный фильтр",
                part_number="FILTER-OIL",
                quantity=Decimal("1.00"),
                unit_price=Decimal("900.00"),
            ),
        ],
    )
    second = MaintenanceRecord(
        car_id=cars[1].id,
        service_date=date(2026, 5, 15),
        mileage=max(0, cars[1].mileage - 5000),
        record_type="Ремонт",
        description="Проверка ходовой части и замена расходных материалов",
        cost=Decimal("8500.00"),
    )
    db.add_all([first, second])


def main() -> None:
    with SessionLocal() as db:
        demo_cars = {
            "student1": [
                {"brand": "BMW", "model": "320i", "year": 2015, "mileage": 170000, "engine_type": "Бензиновый", "fuel_type": "АИ-95"},
                {"brand": "Toyota", "model": "Camry", "year": 2020, "mileage": 85000, "engine_type": "Бензиновый", "fuel_type": "АИ-95"},
                {"brand": "Lada", "model": "Vesta", "year": 2021, "mileage": 40000, "engine_type": "Бензиновый", "fuel_type": "АИ-92"},
            ],
            "student2": [
                {"brand": "Skoda", "model": "Octavia", "year": 2018, "mileage": 120000, "engine_type": "Бензиновый", "fuel_type": "АИ-95"},
                {"brand": "Kia", "model": "Ceed", "year": 2021, "mileage": 65000, "engine_type": "Бензиновый", "fuel_type": "АИ-95"},
                {"brand": "Hyundai", "model": "Solaris", "year": 2019, "mileage": 93000, "engine_type": "Бензиновый", "fuel_type": "АИ-92"},
            ],
        }

        for item in DEMO_USERS:
            user = db.scalar(select(User).where(User.login == item["login"]))
            if user is None:
                user = User(login=item["login"], password_hash=hash_password(item["password"]))
                db.add(user)
                db.flush()
            add_demo_data(db, user, demo_cars[item["login"]])

        db.commit()

    print("Демонстрационные данные добавлены (повторный запуск не дублирует автомобили).")
    print("Учебные аккаунты: student1 / Auto12345! и student2 / Auto67890!")


if __name__ == "__main__":
    main()
