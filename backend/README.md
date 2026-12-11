# АвтоПомощник — FastAPI backend

Backend для учебного проекта. Использует FastAPI, SQLAlchemy 2, Alembic, SQLite, Argon2 password hashes и JWT-сессии с возможностью отзыва при logout.

## Требования

Python 3.14+ (проект проверяется в окружении курса), зависимости из `requirements.txt`.

## Установка в PowerShell

Из папки `C:\src\car\backend`:

```powershell
.\.venv\Scripts\python.exe -m pip install -r requirements.txt
```

## Переменные окружения

Для локального запуска значения по умолчанию уже настроены. Перед публикацией задайте собственный `SECRET_KEY` и HTTPS-адрес API. Не используйте учебные пароли и секрет разработки в production.

```powershell
$env:APP_ENV = "development"
$env:DATABASE_URL = "sqlite:///./data/autopomoshnik.db"
$env:SECRET_KEY = "replace-with-a-long-random-secret"
```

Папка `data` создаётся автоматически при импорте конфигурации.

## Создание/обновление схемы

Из `C:\src\car\backend`:

```powershell
.\.venv\Scripts\python.exe -m alembic upgrade head
```

Миграция `0001_initial` создаёт схему v1. Миграция `0002_car_updated_at` добавляет `cars.updated_at` и заполняет старые строки значением `created_at`.

## Демонстрационные данные

```powershell
.\.venv\Scripts\python.exe seed.py
```

Учебные аккаунты:

- `student1` / `Auto12345!`
- `student2` / `Auto67890!`

Seed повторяемый: если у аккаунта уже есть автомобили, они не добавляются повторно. У каждого пользователя три автомобиля; один автомобиль намеренно без истории обслуживания.

## Запуск API

Из `C:\src\car\backend`:

```powershell
.\.venv\Scripts\python.exe -m uvicorn app.main:app --host 0.0.0.0 --port 8000 --reload
```

Откройте `http://127.0.0.1:8000/docs` и `http://127.0.0.1:8000/health` на компьютере. Для телефона используйте LAN IP компьютера, а не `127.0.0.1`; Windows Firewall должен разрешать входящее соединение на порт 8000. Это только локальная HTTP-разработка. Для сдачи API должен быть опубликован по HTTPS с нормальной проверкой сертификата.

## Основные маршруты

- `POST /auth/login`, `GET /auth/me`, `POST /auth/logout`
- `GET /cars?search=&limit=&offset=`
- `POST /cars`, `GET /cars/{id}`, `PATCH /cars/{id}`, `DELETE /cars/{id}`
- `GET /cars/{id}/maintenance`, `POST /cars/{id}/maintenance`

Приватные маршруты требуют `Authorization: Bearer <access_token>`. Владелец определяется сервером по проверенной сессии, а не принимается из тела запроса.

## Предметное правило

Пробег новой записи обслуживания не может быть меньше текущего пробега автомобиля. Проверка выполняется в условном SQL UPDATE, который одновременно обновляет пробег; если условие не выполнено, API возвращает `409 Conflict`. Одинаковый `idempotency_key` возвращает ранее созданную запись вместо создания дубля. В запросе с клиента рекомендуется генерировать уникальный ключ на одну операцию и повторно использовать его при сетевом retry.

## Связи и удаление

Удаление автомобиля каскадно удаляет его записи обслуживания и запчасти. Внешние ключи SQLite включены при каждом подключении.

## HTTPS и клиент

Локальная разработка использует HTTP и отдельный адрес API. В финальной конфигурации укажите HTTPS base URL во Flutter-клиенте. Отключать проверку TLS-сертификата запрещено.
