from fastapi import FastAPI
from fastapi.middleware.cors import CORSMiddleware
from sqlalchemy import text

from app.core.config import APP_ENV
from app.database.session import engine
from app.routers import auth, cars, maintenance

app = FastAPI(
    title="АвтоПомощник API",
    description="API для учёта автомобилей, технического обслуживания и ремонтов.",
    version="1.0.0",
)

# Для локальной разработки Flutter-клиенту разрешён доступ к API.
# При публикации замените wildcard на конкретные доверенные origins.
if APP_ENV == "development":
    app.add_middleware(
        CORSMiddleware,
        allow_origins=["*"],
        allow_credentials=False,
        allow_methods=["*"],
        allow_headers=["Authorization", "Content-Type"],
    )

app.include_router(auth.router)
app.include_router(cars.router)
app.include_router(maintenance.router)


@app.get("/", tags=["Служебное"])
def root() -> dict[str, str]:
    return {"app": "АвтоПомощник API", "docs": "/docs", "status": "running"}


@app.get("/health", tags=["Служебное"])
def health() -> dict[str, str]:
    with engine.connect() as connection:
        connection.execute(text("SELECT 1"))
    return {"status": "ok", "database": "connected"}
