"""Проверки CRUD автомобилей и изоляции владельцев."""


def test_users_can_only_see_their_own_cars(client, register_account, create_car):
    user_one = register_account("owner_one")
    user_two = register_account("owner_two")

    car = create_car(user_one, brand="BMW", model="320i")

    first_list = client.get("/cars", headers=user_one)
    assert first_list.status_code == 200
    assert [item["id"] for item in first_list.json()["items"]] == [car["id"]]

    second_list = client.get("/cars", headers=user_two)
    assert second_list.status_code == 200
    assert second_list.json()["items"] == []

    hidden_car = client.get(f"/cars/{car['id']}", headers=user_two)
    assert hidden_car.status_code == 404


def test_car_create_search_update_and_delete(client, register_account, create_car):
    headers = register_account("car_crud_user")
    car = create_car(headers, registration_number="а123вс161")

    assert car["registration_number"] == "А123ВС161"

    found = client.get("/cars", params={"search": "А123ВС161"}, headers=headers)
    assert found.status_code == 200
    assert found.json()["total"] == 1

    update = client.patch(
        f"/cars/{car['id']}",
        json={"model": "330i", "registration_number": "М456ОР161"},
        headers=headers,
    )
    assert update.status_code == 200
    assert update.json()["model"] == "330i"
    assert update.json()["registration_number"] == "М456ОР161"

    decrease = client.patch(
        f"/cars/{car['id']}",
        json={"mileage": 99999},
        headers=headers,
    )
    assert decrease.status_code == 409

    deleted = client.delete(f"/cars/{car['id']}", headers=headers)
    assert deleted.status_code == 204

    missing = client.get(f"/cars/{car['id']}", headers=headers)
    assert missing.status_code == 404
