from datetime import date, datetime
from decimal import Decimal
from typing import Literal

from pydantic import BaseModel, ConfigDict, Field, field_validator


class CarCreate(BaseModel):
    brand: str = Field(min_length=1, max_length=80)
    model: str = Field(min_length=1, max_length=100)
    year: int = Field(ge=1900, le=2200)
    mileage: int = Field(ge=0)
    engine_type: str = Field(min_length=1, max_length=40)
    fuel_type: str = Field(min_length=1, max_length=40)
    registration_number: str | None = Field(default=None, max_length=32)

    @field_validator("registration_number", mode="before")
    @classmethod
    def normalize_registration_number(cls, value):
        if value is None:
            return None
        normalized = str(value).strip().upper()
        return normalized or None


class CarUpdate(BaseModel):
    brand: str | None = Field(default=None, min_length=1, max_length=80)
    model: str | None = Field(default=None, min_length=1, max_length=100)
    year: int | None = Field(default=None, ge=1900, le=2200)
    mileage: int | None = Field(default=None, ge=0)
    engine_type: str | None = Field(default=None, min_length=1, max_length=40)
    fuel_type: str | None = Field(default=None, min_length=1, max_length=40)
    registration_number: str | None = Field(default=None, max_length=32)

    @field_validator("registration_number", mode="before")
    @classmethod
    def normalize_registration_number(cls, value):
        if value is None:
            return None
        normalized = str(value).strip().upper()
        return normalized or None


class MaintenancePartCreate(BaseModel):
    name: str = Field(min_length=1, max_length=160)
    part_number: str | None = Field(default=None, max_length=100)
    quantity: Decimal = Field(default=Decimal("1.00"), gt=0, max_digits=10, decimal_places=2)
    unit_price: Decimal = Field(default=Decimal("0.00"), ge=0, max_digits=12, decimal_places=2)


class MaintenanceCreate(BaseModel):
    service_date: date
    mileage: int = Field(ge=0)
    record_type: Literal["ТО", "Ремонт", "Диагностика", "Другое"]
    description: str = Field(min_length=1, max_length=2000)
    cost: Decimal = Field(default=Decimal("0.00"), ge=0, max_digits=12, decimal_places=2)
    idempotency_key: str | None = Field(default=None, min_length=8, max_length=64)
    parts: list[MaintenancePartCreate] = Field(default_factory=list, max_length=50)


class MaintenanceUpdate(BaseModel):
    """Изменяемые поля записи обслуживания. Пропущенные поля не меняются."""
    service_date: date | None = None
    mileage: int | None = Field(default=None, ge=0)
    record_type: Literal["ТО", "Ремонт", "Диагностика", "Другое"] | None = None
    description: str | None = Field(default=None, min_length=1, max_length=2000)
    cost: Decimal | None = Field(default=None, ge=0, max_digits=12, decimal_places=2)
    parts: list[MaintenancePartCreate] | None = Field(default=None, max_length=50)


class MaintenancePartRead(BaseModel):
    model_config = ConfigDict(from_attributes=True)

    id: int
    name: str
    part_number: str | None
    quantity: Decimal
    unit_price: Decimal


class MaintenanceRead(BaseModel):
    model_config = ConfigDict(from_attributes=True)

    id: int
    car_id: int
    service_date: date
    mileage: int
    record_type: str
    description: str
    cost: Decimal
    created_at: datetime
    parts: list[MaintenancePartRead] = Field(default_factory=list)


class CarRead(BaseModel):
    model_config = ConfigDict(from_attributes=True)

    id: int
    owner_id: int
    brand: str
    model: str
    year: int
    mileage: int
    engine_type: str
    fuel_type: str
    registration_number: str | None
    created_at: datetime
    updated_at: datetime


class CarDetail(CarRead):
    maintenance_records: list[MaintenanceRead] = Field(default_factory=list)


class CarPage(BaseModel):
    items: list[CarRead]
    total: int
    limit: int
    offset: int
    has_more: bool
