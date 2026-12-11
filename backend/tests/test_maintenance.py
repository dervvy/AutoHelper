"""Проверки предметного правила, изменения и удаления истории ТО."""


def test_maintenance_rejects_mileage_below_current_odometer(
    client, register_account, create_car, create_maintenance
):
    headers = register_account("maintenance_rule_user")
    car = create_car(headers, mileage=100000)

    created = create_maintenance(headers, car["id"], mileage=101000)
    assert created["mileage"] == 101000

    rejected = client.post(
        f"/cars/{car['id']}/maintenance",
        json={
            "service_date": "2026-04-10",
            "mileage": 100999,
            "record_type": "Ремонт",
            "description": "Пробный ремонт с неправильным пробегом",
            "cost": "1000.00",
            "parts": [],
        },
        headers=headers,
    )
    assert rejected.status_code == 409


def test_maintenance_update_preserves_mileage_order(
    client, register_account, create_car, create_maintenance
):
    headers = register_account("maintenance_edit_user")
    car = create_car(headers, mileage=100000)

    first = create_maintenance(
        headers,
        car["id"],
        service_date="2026-03-10",
        mileage=101000,
        description="Первое ТО",
    )
    create_maintenance(
        headers,
        car["id"],
        service_date="2026-04-10",
        mileage=102000,
        description="Второе ТО",
    )

    invalid_update = client.patch(
        f"/cars/{car['id']}/maintenance/{first['id']}",
        json={"mileage": 102001},
        headers=headers,
    )
    assert invalid_update.status_code == 409

    valid_update = client.patch(
        f"/cars/{car['id']}/maintenance/{first['id']}",
        json={"mileage": 101500, "description": "Исправленное первое ТО"},
        headers=headers,
    )
    assert valid_update.status_code == 200
    assert valid_update.json()["mileage"] == 101500
    assert valid_update.json()["description"] == "Исправленное первое ТО"


def test_maintenance_delete_and_owner_isolation(
    client, register_account, create_car, create_maintenance
):
    owner = register_account("maintenance_owner")
    other_user = register_account("maintenance_other")
    car = create_car(owner, mileage=100000)
    record = create_maintenance(owner, car["id"], mileage=101000)

    forbidden = client.delete(
        f"/cars/{car['id']}/maintenance/{record['id']}",
        headers=other_user,
    )
    assert forbidden.status_code == 404

    deleted = client.delete(
        f"/cars/{car['id']}/maintenance/{record['id']}",
        headers=owner,
    )
    assert deleted.status_code == 204

    history = client.get(f"/cars/{car['id']}/maintenance", headers=owner)
    assert history.status_code == 200
    assert history.json() == []

    # Удаление исторической записи не уменьшает показание одометра автомобиля.
    current_car = client.get(f"/cars/{car['id']}", headers=owner)
    assert current_car.status_code == 200
    assert current_car.json()["mileage"] == 101000


def test_maintenance_idempotency_key_prevents_duplicate_records(
    client, register_account, create_car, create_maintenance
):
    headers = register_account("maintenance_idempotency")
    car = create_car(headers, mileage=100000)
    payload = {
        "service_date": "2026-03-10",
        "mileage": 101000,
        "record_type": "ТО",
        "description": "Повторяемый запрос",
        "cost": "500.00",
        "idempotency_key": "test-key-0001",
        "parts": [],
    }

    first = client.post(f"/cars/{car['id']}/maintenance", json=payload, headers=headers)
    second = client.post(f"/cars/{car['id']}/maintenance", json=payload, headers=headers)

    assert first.status_code == 201
    assert second.status_code == 201
    assert first.json()["id"] == second.json()["id"]

    history = client.get(f"/cars/{car['id']}/maintenance", headers=headers)
    assert len(history.json()) == 1
