from datetime import datetime, timezone

from fastapi import APIRouter, Depends, HTTPException, Query, Response, status
from sqlalchemy import func, or_, select
from sqlalchemy.orm import Session, selectinload

from app.core.dependencies import get_current_user
from app.database.session import get_db
from app.models import Car, MaintenanceRecord, User
from app.schemas.cars import CarCreate, CarDetail, CarPage, CarRead, CarUpdate

router = APIRouter(prefix="/cars", tags=["Автомобили"])


def _get_owned_car(db: Session, car_id: int, owner_id: int) -> Car:
    car = db.scalar(
        select(Car).where(Car.id == car_id, Car.owner_id == owner_id)
    )
    if car is None:
        raise HTTPException(status_code=404, detail="Автомобиль не найден")
    return car


@router.get("", response_model=CarPage)
def list_cars(
    search: str | None = Query(default=None, max_length=100),
    limit: int = Query(default=20, ge=1, le=100),
    offset: int = Query(default=0, ge=0),
    db: Session = Depends(get_db),
    current_user: User = Depends(get_current_user),
) -> CarPage:
    statement = select(Car).where(Car.owner_id == current_user.id)
    count_statement = select(func.count(Car.id)).where(Car.owner_id == current_user.id)

    normalized_search = search.strip() if search else ""
    if normalized_search:
        pattern = f"%{normalized_search}%"
        condition = or_(Car.brand.ilike(pattern), Car.model.ilike(pattern), Car.registration_number.ilike(pattern))
        statement = statement.where(condition)
        count_statement = count_statement.where(condition)

    total = db.scalar(count_statement) or 0
    items = list(
        db.scalars(
            statement.order_by(Car.brand.asc(), Car.model.asc(), Car.id.asc())
            .offset(offset)
            .limit(limit)
        ).all()
    )
    return CarPage(
        items=items,
        total=total,
        limit=limit,
        offset=offset,
        has_more=offset + len(items) < total,
    )


@router.post("", response_model=CarRead, status_code=status.HTTP_201_CREATED)
def create_car(
    payload: CarCreate,
    db: Session = Depends(get_db),
    current_user: User = Depends(get_current_user),
) -> Car:
    car = Car(owner_id=current_user.id, **payload.model_dump())
    db.add(car)
    db.commit()
    db.refresh(car)
    return car


@router.get("/{car_id}", response_model=CarDetail)
def get_car(
    car_id: int,
    db: Session = Depends(get_db),
    current_user: User = Depends(get_current_user),
) -> Car:
    car = db.scalar(
        select(Car)
        .where(Car.id == car_id, Car.owner_id == current_user.id)
        .options(
            selectinload(Car.maintenance_records).selectinload(MaintenanceRecord.parts)
        )
    )
    if car is None:
        raise HTTPException(status_code=404, detail="Автомобиль не найден")
    return car


@router.patch("/{car_id}", response_model=CarRead)
def update_car(
    car_id: int,
    payload: CarUpdate,
    db: Session = Depends(get_db),
    current_user: User = Depends(get_current_user),
) -> Car:
    car = _get_owned_car(db, car_id, current_user.id)
    changes = payload.model_dump(exclude_unset=True)

    if "mileage" in changes and changes["mileage"] is not None:
        if changes["mileage"] < car.mileage:
            raise HTTPException(
                status_code=409,
                detail=f"Пробег нельзя уменьшить. Текущий пробег: {car.mileage} км",
            )

    # None is meaningful for registration_number: the owner can clear a plate.
    if "registration_number" in changes:
        car.registration_number = changes["registration_number"]

    for field, value in changes.items():
        if field == "registration_number":
            continue
        if value is not None:
            setattr(car, field, value)
    car.updated_at = datetime.now(timezone.utc).replace(tzinfo=None)
    db.commit()
    db.refresh(car)
    return car


@router.delete("/{car_id}", status_code=status.HTTP_204_NO_CONTENT)
def delete_car(
    car_id: int,
    db: Session = Depends(get_db),
    current_user: User = Depends(get_current_user),
) -> Response:
    car = _get_owned_car(db, car_id, current_user.id)
    db.delete(car)
    db.commit()
    return Response(status_code=status.HTTP_204_NO_CONTENT)
