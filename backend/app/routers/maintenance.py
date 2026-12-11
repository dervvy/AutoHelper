from datetime import datetime, timezone

from fastapi import APIRouter, Depends, HTTPException, Response, status
from sqlalchemy import and_, or_, select, update
from sqlalchemy.exc import IntegrityError
from sqlalchemy.orm import Session, selectinload

from app.core.dependencies import get_current_user
from app.database.session import get_db
from app.models import Car, MaintenancePart, MaintenanceRecord, User
from app.schemas.cars import MaintenanceCreate, MaintenanceRead, MaintenanceUpdate

router = APIRouter(prefix="/cars/{car_id}/maintenance", tags=["Техническое обслуживание"])


def _get_owned_car(db: Session, car_id: int, owner_id: int) -> Car:
    car = db.scalar(select(Car).where(Car.id == car_id, Car.owner_id == owner_id))
    if car is None:
        raise HTTPException(status_code=404, detail="Автомобиль не найден")
    return car


@router.get("", response_model=list[MaintenanceRead])
def list_maintenance(
    car_id: int,
    db: Session = Depends(get_db),
    current_user: User = Depends(get_current_user),
) -> list[MaintenanceRecord]:
    _get_owned_car(db, car_id, current_user.id)
    return list(
        db.scalars(
            select(MaintenanceRecord)
            .where(MaintenanceRecord.car_id == car_id)
            .options(selectinload(MaintenanceRecord.parts))
            .order_by(MaintenanceRecord.service_date.desc(), MaintenanceRecord.id.desc())
        ).all()
    )


@router.post("", response_model=MaintenanceRead, status_code=status.HTTP_201_CREATED)
def create_maintenance(
    car_id: int,
    payload: MaintenanceCreate,
    db: Session = Depends(get_db),
    current_user: User = Depends(get_current_user),
) -> MaintenanceRecord:
    # Повтор запроса с тем же ключом возвращает уже созданную запись.
    if payload.idempotency_key:
        existing = db.scalar(
            select(MaintenanceRecord)
            .where(MaintenanceRecord.idempotency_key == payload.idempotency_key)
            .options(selectinload(MaintenanceRecord.parts))
        )
        if existing is not None:
            existing_car = db.get(Car, existing.car_id)
            if (
                existing_car is None
                or existing_car.owner_id != current_user.id
                or existing.car_id != car_id
            ):
                raise HTTPException(status_code=409, detail="Ключ запроса уже использован")
            return existing

    # Атомарное условное обновление: если пробег меньше текущего, строка не изменится.
    result = db.execute(
        update(Car)
        .where(
            Car.id == car_id,
            Car.owner_id == current_user.id,
            Car.mileage <= payload.mileage,
        )
        .values(mileage=payload.mileage, updated_at=datetime.now(timezone.utc).replace(tzinfo=None))
    )

    if result.rowcount != 1:
        db.rollback()
        car = db.scalar(select(Car).where(Car.id == car_id, Car.owner_id == current_user.id))
        if car is None:
            raise HTTPException(status_code=404, detail="Автомобиль не найден")
        raise HTTPException(
            status_code=409,
            detail=(
                f"Пробег записи ({payload.mileage} км) меньше текущего пробега "
                f"автомобиля ({car.mileage} км)"
            ),
        )

    record = MaintenanceRecord(
        car_id=car_id,
        service_date=payload.service_date,
        mileage=payload.mileage,
        record_type=payload.record_type,
        description=payload.description,
        cost=payload.cost,
        idempotency_key=payload.idempotency_key,
        parts=[
            MaintenancePart(
                name=part.name,
                part_number=part.part_number,
                quantity=part.quantity,
                unit_price=part.unit_price,
            )
            for part in payload.parts
        ],
    )
    db.add(record)

    try:
        db.commit()
    except IntegrityError:
        db.rollback()
        if payload.idempotency_key:
            existing = db.scalar(
                select(MaintenanceRecord)
                .where(MaintenanceRecord.idempotency_key == payload.idempotency_key)
                .options(selectinload(MaintenanceRecord.parts))
            )
            if existing is not None and existing.car_id == car_id:
                existing_car = db.get(Car, existing.car_id)
                if existing_car is not None and existing_car.owner_id == current_user.id:
                    return existing
        raise HTTPException(status_code=409, detail="Конфликт при сохранении записи обслуживания")

    db.refresh(record)
    return record


@router.patch("/{record_id}", response_model=MaintenanceRead)
def update_maintenance(
    car_id: int,
    record_id: int,
    payload: MaintenanceUpdate,
    db: Session = Depends(get_db),
    current_user: User = Depends(get_current_user),
) -> MaintenanceRecord:
    """Изменяет запись и проверяет, что пробег не нарушает хронологию истории."""
    changes = payload.model_dump(exclude_unset=True)
    if not changes:
        raise HTTPException(status_code=422, detail="Не указаны поля для изменения")
    if any(value is None for value in changes.values()):
        raise HTTPException(status_code=422, detail="Переданные поля не могут иметь значение null")

    # Сначала выполняем запись в строку автомобиля: в SQLite это получает write lock
    # и не позволяет двум одновременным изменениям пройти проверку по старому состоянию.
    lock_result = db.execute(
        update(Car)
        .where(Car.id == car_id, Car.owner_id == current_user.id)
        .values(updated_at=datetime.now(timezone.utc).replace(tzinfo=None))
    )
    if lock_result.rowcount != 1:
        db.rollback()
        raise HTTPException(status_code=404, detail="Автомобиль не найден")

    record = db.scalar(
        select(MaintenanceRecord)
        .where(MaintenanceRecord.id == record_id, MaintenanceRecord.car_id == car_id)
        .options(selectinload(MaintenanceRecord.parts))
    )
    if record is None:
        db.rollback()
        raise HTTPException(status_code=404, detail="Запись обслуживания не найдена")

    new_date = changes.get("service_date", record.service_date)
    new_mileage = changes.get("mileage", record.mileage)

    previous_record = db.scalar(
        select(MaintenanceRecord)
        .where(
            MaintenanceRecord.car_id == car_id,
            MaintenanceRecord.id != record_id,
            or_(
                MaintenanceRecord.service_date < new_date,
                and_(MaintenanceRecord.service_date == new_date, MaintenanceRecord.id < record_id),
            ),
        )
        .order_by(MaintenanceRecord.service_date.desc(), MaintenanceRecord.id.desc())
        .limit(1)
    )
    next_record = db.scalar(
        select(MaintenanceRecord)
        .where(
            MaintenanceRecord.car_id == car_id,
            MaintenanceRecord.id != record_id,
            or_(
                MaintenanceRecord.service_date > new_date,
                and_(MaintenanceRecord.service_date == new_date, MaintenanceRecord.id > record_id),
            ),
        )
        .order_by(MaintenanceRecord.service_date.asc(), MaintenanceRecord.id.asc())
        .limit(1)
    )

    if previous_record is not None and new_mileage < previous_record.mileage:
        db.rollback()
        raise HTTPException(
            status_code=409,
            detail=(
                f"Пробег записи ({new_mileage} км) меньше пробега предыдущей записи "
                f"({previous_record.mileage} км)"
            ),
        )
    if next_record is not None and new_mileage > next_record.mileage:
        db.rollback()
        raise HTTPException(
            status_code=409,
            detail=(
                f"Пробег записи ({new_mileage} км) больше пробега следующей записи "
                f"({next_record.mileage} км)"
            ),
        )

    for field in ("service_date", "mileage", "record_type", "description", "cost"):
        if field in changes:
            setattr(record, field, changes[field])

    # Если пробег записи увеличили, текущий пробег автомобиля тоже можно увеличить.
    # Уменьшение исторической записи не уменьшает текущий одометр автомобиля.
    car = db.scalar(select(Car).where(Car.id == car_id, Car.owner_id == current_user.id))
    if car is not None and new_mileage > car.mileage:
        car.mileage = new_mileage

    # Переданный список запчастей полностью заменяет прежний; [] удаляет все запчасти.
    if "parts" in changes:
        record.parts = [
            MaintenancePart(
                name=part.name,
                part_number=part.part_number,
                quantity=part.quantity,
                unit_price=part.unit_price,
            )
            for part in payload.parts or []
        ]

    try:
        db.commit()
    except IntegrityError:
        db.rollback()
        raise HTTPException(status_code=409, detail="Конфликт при изменении записи обслуживания")

    db.refresh(record)
    return record


@router.delete("/{record_id}", status_code=status.HTTP_204_NO_CONTENT)
def delete_maintenance(
    car_id: int,
    record_id: int,
    db: Session = Depends(get_db),
    current_user: User = Depends(get_current_user),
) -> Response:
    """Удаляет запись обслуживания только у автомобиля текущего пользователя.

    Запчасти удаляются каскадно через связь MaintenanceRecord.parts и внешний
    ключ maintenance_parts. Пробег автомобиля намеренно не уменьшается:
    показание одометра остаётся монотонным даже после удаления записи истории.
    """
    _get_owned_car(db, car_id, current_user.id)
    record = db.scalar(
        select(MaintenanceRecord).where(
            MaintenanceRecord.id == record_id,
            MaintenanceRecord.car_id == car_id,
        )
    )
    if record is None:
        raise HTTPException(status_code=404, detail="Запись обслуживания не найдена")

    db.delete(record)
    db.commit()
    return Response(status_code=status.HTTP_204_NO_CONTENT)
